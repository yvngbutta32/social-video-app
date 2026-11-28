import { Hono } from 'hono';
import { zValidator } from '@hono/zod-validator';
import { z } from 'zod';
import { HTTPException } from 'hono/http-exception';
import { createHash } from 'node:crypto';

import type { Variables } from '../index.js';
import { prisma } from '../lib/prisma.js';
import {
  buildGrowthExperimentPlan,
  supportedGrowthPlatforms,
  type GrowthObjective,
  type GrowthPlatform,
} from '../lib/growth-plan.js';
import { requireSelectedCreatorWorkspaceResourceAccess, requireSelectedWorkspaceResourceAccess } from '../lib/pilot-access.js';
import { evaluateLearningSignal } from '../lib/growth-learning.js';
import { assessCreatorWorkflowReadiness } from '../lib/reliability.js';
import { buildExperimentScorecard } from '../lib/experiment-scorecard.js';
import { buildReachPlan } from '../lib/reach-plan.js';
import { metricFreshness } from '../lib/metric-ingestion.js';
import { enqueueClipBatchItemRendering, enqueueVariantRendering } from '../lib/processing-dispatch.js';
import { createPrivatePreviewUrl } from '../lib/source-storage.js';

type ReadinessScheduledPost = { status: 'draft' | 'scheduled' | 'posting' | 'posted' | 'failed' | 'cancelled'; retryCount: number; errorMessage?: string | null };
type LearningRouteMetric = { views?: number | bigint | string | { toString(): string } | null; likes?: number | bigint | string | { toString(): string } | null; comments?: number | bigint | string | { toString(): string } | null; shares?: number | bigint | string | { toString(): string } | null; saves?: number | bigint | string | { toString(): string } | null; followerGain?: number | bigint | string | { toString(): string } | null; completionRate?: number | bigint | string | { toString(): string } | null };
type ScorecardRouteMetric = LearningRouteMetric & { scheduledPostId: string; variantId?: string | null; platform: string; recordedAt: Date; importedAt: Date | null; provenance: unknown };
import { createClipCandidates, createTranscriptClipCandidates, extractClipAnalysis } from '../lib/clip-candidates.js';
import {
  adaptationRecipeSchema,
  applyManualAdaptationEdit,
  createAutomaticAdaptationRecipe,
  manualAdaptationEditSchema,
  parseAdaptationRecipe,
} from '../lib/adaptation-recipe.js';

const sourceSchema = z.object({
  videoId: z.string().uuid(),
});

const planSchema = sourceSchema.extend({
  platforms: z.array(z.enum(supportedGrowthPlatforms)).min(1).max(supportedGrowthPlatforms.length),
  objective: z.enum(['views', 'engagement', 'followers', 'retention']).default('retention'),
  creatorBrief: z.string().trim().max(280).optional().default(''),
});

const learningQuerySchema = z.object({
  objective: z.enum(['views', 'engagement', 'followers', 'retention']).default('retention'),
});

const clipCandidateQuerySchema = z.object({
  platform: z.enum(supportedGrowthPlatforms).default('tiktok'),
});

const clipBatchRenderSchema = z.object({
  planId: z.string().min(1).max(180),
  items: z.array(z.object({
    batchItemId: z.string().min(1).max(180),
    candidateId: z.string().min(1).max(180),
    platform: z.enum(supportedGrowthPlatforms),
    title: z.string().trim().min(1).max(180),
    revision: z.number().int().positive(),
    sourceRange: z.object({
      startSeconds: z.number().finite().min(0),
      endSeconds: z.number().finite().positive(),
    }).refine((range) => range.endSeconds > range.startSeconds, { message: 'The batch item end must be after its start.' }),
  })).min(1).max(24),
});

function videoFingerprint(video: {
  title: string | null;
  description: string | null;
  durationSeconds: number | null;
  transcript: string | null;
  width: number | null;
  height: number | null;
  createdAt: Date;
}) {
  const transcriptWords = video.transcript?.trim().split(/\s+/).filter(Boolean).length ?? 0;
  const vertical = (video.height ?? 0) > (video.width ?? 0);
  const duration = video.durationSeconds ?? 0;

  return {
    source: {
      title: video.title ?? 'Untitled source video',
      description: video.description,
      durationSeconds: video.durationSeconds,
      orientation: vertical ? 'vertical' : 'landscape_or_square',
      transcriptWords,
      receivedAt: video.createdAt,
    },
    durableSignals: [
      {
        label: 'Format fit',
        value: vertical ? 'Vertical source is ready for short-form adaptation' : 'Source can be reframed for vertical short-form adaptation',
        evidence: vertical ? 'The original already uses a vertical frame.' : 'The system should select a vertical-safe crop before creating variants.',
      },
      {
        label: 'Source density',
        value: transcriptWords > 75 ? 'Multiple spoken proof points available' : 'Concise source with room for a sharper opening',
        evidence: transcriptWords > 75 ? `${transcriptWords} transcript words provide several candidate proof beats.` : 'The first adaptation should preserve the clearest original claim.',
      },
      {
        label: 'Run-time strategy',
        value: duration > 60 ? 'Prioritize one focused excerpt per experiment' : 'Preserve the core narrative as a concise test',
        evidence: duration > 60 ? 'Longer sources benefit from selective proof extraction.' : 'The source is already compact enough for short-form testing.',
      },
    ],
    guardrails: [
      'This fingerprint identifies testable creative signals; it does not predict or guarantee virality.',
      'Only the creator workspace may prepare experiments from this source asset.',
      'Each generated plan remains linked to the source video for auditability.',
    ],
  };
}

export function createGrowthRoutes() {
  const app = new Hono<{ Variables: Variables }>();

  app.post('/source-fingerprint', zValidator('json', sourceSchema), async (c: any) => {
    const actor = c.get('user');
    const input = c.req.valid('json');

    const video = await prisma.video.findUnique({
      where: { id: input.videoId },
      select: {
        id: true,
        workspaceId: true,
        title: true,
        description: true,
        durationSeconds: true,
        transcript: true,
        width: true,
        height: true,
        createdAt: true,
      },
    });

    if (!video) {
      throw new HTTPException(404, { message: 'Source video not found' });
    }

    await requireSelectedWorkspaceResourceAccess(c, actor, video.workspaceId);

    return c.json({
      data: {
        videoId: video.id,
        ...videoFingerprint(video),
      },
    });
  });

  app.post('/experiment-plan', zValidator('json', planSchema), async (c: any) => {
    const actor = c.get('user');
    const input = c.req.valid('json');

    const video = await prisma.video.findUnique({
      where: { id: input.videoId },
      select: {
        id: true,
        workspaceId: true,
        title: true,
        transcript: true,
        durationSeconds: true,
        status: true,
      },
    });

    if (!video) {
      throw new HTTPException(404, { message: 'Source video not found' });
    }

    await requireSelectedWorkspaceResourceAccess(c, actor, video.workspaceId);

    if (video.status !== 'ready') {
      throw new HTTPException(409, { message: 'Source video must finish processing before experiments can be prepared' });
    }

    const accounts = await prisma.socialAccount.findMany({
      where: {
        workspaceId: video.workspaceId,
        platform: { in: input.platforms },
        isActive: true,
      },
      select: { id: true, platform: true, username: true, displayName: true },
    });

    const connectedPlatforms = new Set(accounts.map((account: { platform: string }) => account.platform));
    const requestedPlatforms = input.platforms as GrowthPlatform[];
    const missingPlatforms = requestedPlatforms.filter((platform: GrowthPlatform) => !connectedPlatforms.has(platform));
    const experiments = buildGrowthExperimentPlan({
      sourceTitle: video.title,
      transcript: video.transcript,
      platforms: requestedPlatforms,
      objective: input.objective as GrowthObjective,
      creatorBrief: input.creatorBrief,
    });
    const briefFingerprint = createHash('sha256').update(input.creatorBrief).digest('hex').slice(0, 16);
    const persistedVariants = await prisma.$transaction(async (tx: any) => Promise.all(experiments.map(async (experiment) => {
      const planKey = `${video.id}:${experiment.platform}:${input.objective}:${briefFingerprint}`;
      const candidates = await tx.videoVariant.findMany({ where: { videoId: video.id, platform: experiment.platform }, orderBy: { createdAt: 'desc' }, select: { id: true, generationParams: true, status: true, minioObjectKey: true } });
      const existingPlanned = candidates.find((candidate: { generationParams: unknown }) => (candidate.generationParams as { planKey?: string } | null)?.planKey === planKey);
      const existing = existingPlanned;
      if (existing) {
        const priorParams = (existing.generationParams as Record<string, unknown> | null) ?? {};
        const adaptationRecipe = parseAdaptationRecipe(priorParams.adaptationRecipe) ?? createAutomaticAdaptationRecipe({
          platform: experiment.platform,
          sourceVideoId: video.id,
          durationSeconds: video.durationSeconds,
          headline: experiment.hook,
        });
        return tx.videoVariant.update({ where: { id: existing.id }, data: { variantType: experiment.variantType, hookText: experiment.hook, caption: experiment.caption, aspectRatio: experiment.aspectRatio, generationParams: { ...priorParams, planKey, objective: input.objective, creatorBrief: input.creatorBrief, sourceVideoId: video.id, adaptationRecipe, renderingBoundary: existing.status === 'ready' ? 'processor_variant_ready' : 'processor_variant_render_required' } }, select: { id: true, status: true } });
      }
      const adaptationRecipe = createAutomaticAdaptationRecipe({
        platform: experiment.platform,
        sourceVideoId: video.id,
        durationSeconds: video.durationSeconds,
        headline: experiment.hook,
      });
      return tx.videoVariant.create({ data: { videoId: video.id, variantType: experiment.variantType, aspectRatio: experiment.aspectRatio, hookText: experiment.hook, caption: experiment.caption, platform: experiment.platform, status: 'pending', generationParams: { planKey, objective: input.objective, creatorBrief: input.creatorBrief, sourceVideoId: video.id, adaptationRecipe, renderingBoundary: 'processor_variant_render_required' } }, select: { id: true, status: true } });
    })));
    const experimentsWithVariants = experiments.map((experiment, index) => {
      const destination = accounts.find((account: { platform: string }) => account.platform === experiment.platform) ?? null;
      const variant = persistedVariants[index];
      return { ...experiment, variantId: variant.id, destination, availability: !connectedPlatforms.has(experiment.platform) ? 'account_connection_required' : variant.status === 'ready' ? 'ready_for_creator_approval' : 'variant_rendering_required' };
    });

    return c.json({
      data: {
        sourceVideoId: video.id,
        objective: input.objective,
        creatorBrief: input.creatorBrief,
        experiments: experimentsWithVariants,
        missingPlatforms,
        nextStep: missingPlatforms.length > 0
          ? 'Connect the missing accounts and wait for variant rendering before approving those experiments.'
          : 'Review the planned experiments. Variants must finish rendering before explicit creator approval can prepare them for publishing.',
        safeguards: [
          'The system prepares creator-specific hypotheses and does not guarantee reach, virality, or platform placement.',
          'A creator brief is private editorial direction for draft preparation; it does not instruct a platform or guarantee an outcome.',
          'No experiment is scheduled or published by this endpoint.',
          'Approved publishing requires a rendered variant, separate creator action, and active connected account.',
          'Planning creates a pending variant record; it does not claim that media rendering has completed.',
        ],
      },
    });
  });

  app.get('/clip-candidates/:videoId', zValidator('query', clipCandidateQuerySchema), async (c: any) => {
    const actor = c.get('user');
    const videoId = c.req.param('videoId');
    const { platform } = c.req.valid('query');
    const video = await prisma.video.findUnique({
      where: { id: videoId },
      select: {
        id: true,
        workspaceId: true,
        durationSeconds: true,
        variants: { select: { generationParams: true }, orderBy: { createdAt: 'asc' } },
      },
    });
    if (!video) throw new HTTPException(404, { message: 'Source video not found' });
    await requireSelectedWorkspaceResourceAccess(c, actor, video.workspaceId);

    const automaticRecipe = createAutomaticAdaptationRecipe({
      platform,
      sourceVideoId: video.id,
      durationSeconds: video.durationSeconds,
    });
    const { scenes, captions, transcript } = extractClipAnalysis(video.variants);
    const preferredDurationSeconds = automaticRecipe.sourceRange.endSeconds - automaticRecipe.sourceRange.startSeconds;
    const transcriptCandidates = transcript
      ? createTranscriptClipCandidates({ durationSeconds: Math.max(0, video.durationSeconds ?? 0), preferredDurationSeconds, transcript })
      : [];
    const candidates = transcriptCandidates.length > 0
      ? transcriptCandidates
      : createClipCandidates({ durationSeconds: video.durationSeconds, preferredDurationSeconds, scenes, captions });

    return c.json({
      data: {
        videoId: video.id,
        platform,
        candidates,
        transcript: transcript ?? {
          state: 'unavailable',
          transcriptId: null,
          provider: null,
          modelVersion: null,
          language: null,
          wordCount: 0,
          words: [],
        },
        evidence: {
          sceneCount: scenes.length,
          captionCueCount: captions.length,
          analysisState: transcript?.state === 'word_level'
            ? 'word_level_transcript_available'
            : scenes.length > 0
              ? 'scene_detection_available'
              : 'opening_fallback_only',
        },
        safeguards: [
          'Candidates are editable clip drafts based on available processor scene boundaries.',
          'No candidate is represented as guaranteed to be the best moment or to produce reach, followers, likes, or views.',
          'Creator selection and a separate render are required before a new artifact exists.',
        ],
      },
    });
  });

  app.post('/clip-batches/:videoId/render', zValidator('json', clipBatchRenderSchema), async (c: any) => {
    const actor = c.get('user');
    const videoId = c.req.param('videoId');
    const input = c.req.valid('json');
    const video = await prisma.video.findUnique({
      where: { id: videoId },
      select: {
        id: true,
        workspaceId: true,
        durationSeconds: true,
        variants: { select: { id: true, status: true, minioObjectKey: true, generationParams: true }, orderBy: { createdAt: 'asc' } },
      },
    });
    if (!video) throw new HTTPException(404, { message: 'Source video not found' });
    await requireSelectedCreatorWorkspaceResourceAccess(c, actor, video.workspaceId);

    const results = await Promise.all(input.items.map(async (item: z.infer<typeof clipBatchRenderSchema>['items'][number]) => {
      const existing = video.variants.find((variant) => {
        const params = variant.generationParams;
        return Boolean(params && typeof params === 'object' && !Array.isArray(params) && (params as Record<string, unknown>).clipBatchItemId === item.batchItemId);
      });
      const priorParams = existing && existing.generationParams && typeof existing.generationParams === 'object' && !Array.isArray(existing.generationParams)
        ? existing.generationParams as Record<string, unknown>
        : {};
      const priorRevision = typeof priorParams.clipBatchItemRevision === 'number' ? priorParams.clipBatchItemRevision : 0;
      if (existing?.status === 'ready' && existing.minioObjectKey && priorRevision === item.revision) {
        return { batchItemId: item.batchItemId, variantId: existing.id, revision: item.revision, status: 'ready' as const, jobId: null, errorMessage: null };
      }

      try {
        const baseRecipe = parseAdaptationRecipe(priorParams.adaptationRecipe) ?? createAutomaticAdaptationRecipe({
          platform: item.platform as GrowthPlatform,
          sourceVideoId: video.id,
          durationSeconds: video.durationSeconds,
          headline: item.title,
        });
        const recipe = applyManualAdaptationEdit(baseRecipe, {
          sourceRange: item.sourceRange,
          clipCandidateId: item.candidateId,
          headline: item.title,
        });
        if (video.durationSeconds !== null && recipe.sourceRange.endSeconds > video.durationSeconds) {
          throw new Error('The batch item range exceeds the source media duration');
        }
        const generationParams = {
          ...priorParams,
          adaptationRecipe: recipe,
          clipBatchPlanId: input.planId,
          clipBatchItemId: item.batchItemId,
          clipBatchItemRevision: item.revision,
          selectedClipCandidateId: item.candidateId,
          renderingBoundary: 'clip_batch_item_render_required',
          lastEditedBy: actor.id,
          lastEditedAt: new Date().toISOString(),
        };
        const saved = existing
          ? await prisma.videoVariant.update({ where: { id: existing.id }, data: { status: 'pending', completedAt: null, errorMessage: null, caption: item.title, platform: item.platform, generationParams }, select: { id: true } })
          : await prisma.videoVariant.create({ data: { videoId: video.id, variantType: 'clip_batch_item', aspectRatio: recipe.output.aspectRatio, caption: item.title, platform: item.platform, status: 'pending', generationParams }, select: { id: true } });
        const renderJob = await enqueueClipBatchItemRendering(saved.id, item.batchItemId, item.revision);
        await prisma.videoVariant.update({ where: { id: saved.id }, data: { generationParams: { ...generationParams, renderJobId: renderJob.jobId } } });
        return { batchItemId: item.batchItemId, variantId: saved.id, revision: item.revision, status: renderJob.status === 'completed' ? 'ready' as const : 'queued' as const, jobId: renderJob.jobId, errorMessage: null };
      } catch (error) {
        if (existing) {
          await prisma.videoVariant.update({ where: { id: existing.id }, data: { status: 'failed', errorMessage: error instanceof Error ? error.message : 'The batch item could not be queued' } });
        }
        return { batchItemId: item.batchItemId, variantId: existing?.id ?? null, revision: item.revision, status: 'failed' as const, jobId: null, errorMessage: error instanceof Error ? error.message : 'The batch item could not be queued' };
      }
    }));

    return c.json({ data: {
      videoId: video.id,
      planId: input.planId,
      items: results,
      summary: {
        total: results.length,
        queued: results.filter((item) => item.status === 'queued').length,
        ready: results.filter((item) => item.status === 'ready').length,
        failed: results.filter((item) => item.status === 'failed').length,
      },
      nextStep: 'Each successful item has its own durable variant and idempotent render job. Retry failed items individually after the processor reports availability.',
    } });
  });

  app.get('/clip-batches/:videoId/status', async (c: any) => {
    const actor = c.get('user');
    const videoId = c.req.param('videoId');
    const planId = c.req.query('planId')?.trim();
    if (!planId) throw new HTTPException(400, { message: 'planId is required' });

    const video = await prisma.video.findUnique({
      where: { id: videoId },
      select: {
        id: true,
        workspaceId: true,
        variants: { select: { id: true, status: true, minioObjectKey: true, thumbnailObjectKey: true, completedAt: true, errorMessage: true, generationParams: true }, orderBy: { createdAt: 'asc' } },
      },
    });
    if (!video) throw new HTTPException(404, { message: 'Source video not found' });
    await requireSelectedCreatorWorkspaceResourceAccess(c, actor, video.workspaceId);

    const items = video.variants.flatMap((variant) => {
      const params = variant.generationParams;
      if (!params || typeof params !== 'object' || Array.isArray(params)) return [];
      const metadata = params as Record<string, unknown>;
      if (metadata.clipBatchPlanId !== planId || typeof metadata.clipBatchItemId !== 'string') return [];
      const revision = typeof metadata.clipBatchItemRevision === 'number' && Number.isInteger(metadata.clipBatchItemRevision)
        ? metadata.clipBatchItemRevision
        : 1;
      const status = variant.status === 'ready'
        ? 'ready' as const
        : variant.status === 'failed'
          ? 'failed' as const
          : variant.status === 'generating'
            ? 'rendering' as const
            : 'queued' as const;
      return [{
        batchItemId: metadata.clipBatchItemId,
        variantId: variant.id,
        revision,
        status,
        jobId: typeof metadata.renderJobId === 'string' ? metadata.renderJobId : null,
        artifact: variant.minioObjectKey ? { objectKey: variant.minioObjectKey, thumbnailObjectKey: variant.thumbnailObjectKey, completedAt: variant.completedAt } : null,
        errorMessage: variant.errorMessage,
      }];
    });
    const summary = {
      total: items.length,
      queued: items.filter((item) => item.status === 'queued').length,
      rendering: items.filter((item) => item.status === 'rendering').length,
      ready: items.filter((item) => item.status === 'ready').length,
      failed: items.filter((item) => item.status === 'failed').length,
    };
    return c.json({ data: {
      videoId: video.id,
      planId,
      items,
      summary,
      nextStep: summary.queued || summary.rendering
        ? 'The processor is still working. Refresh this private batch to reconcile each item.'
        : summary.failed
          ? 'Retry failed items individually after reviewing the processor error.'
          : 'All available private artifacts are ready for creator review; nothing has been published.',
    } });
  });

  app.get('/adaptations/:variantId', async (c: any) => {
    const actor = c.get('user');
    const variantId = c.req.param('variantId');
    const variant = await prisma.videoVariant.findUnique({
      where: { id: variantId },
      select: {
        id: true,
        platform: true,
        status: true,
        minioObjectKey: true,
        thumbnailObjectKey: true,
        completedAt: true,
        errorMessage: true,
        generationParams: true,
        video: { select: { id: true, workspaceId: true, durationSeconds: true } },
      },
    });
    if (!variant) throw new HTTPException(404, { message: 'Adaptation variant not found' });
    await requireSelectedWorkspaceResourceAccess(c, actor, variant.video.workspaceId);

    const params = (variant.generationParams as Record<string, unknown> | null) ?? {};
    const recipe = adaptationRecipeSchema.parse(
      parseAdaptationRecipe(params.adaptationRecipe) ?? createAutomaticAdaptationRecipe({
        platform: variant.platform as GrowthPlatform,
        sourceVideoId: variant.video.id,
        durationSeconds: variant.video.durationSeconds,
      })
    );

    return c.json({
      data: {
        variantId: variant.id,
        platform: variant.platform,
        status: variant.status,
        recipe,
        artifact: variant.minioObjectKey
          ? {
            objectKey: variant.minioObjectKey,
            thumbnailObjectKey: variant.thumbnailObjectKey,
            completedAt: variant.completedAt,
            state: variant.status === 'ready' ? 'current_recipe_rendered' : 'previous_recipe_artifact_available',
          }
          : null,
        renderState: params.renderingBoundary ?? 'processor_variant_render_required',
        quality: params.artifactQuality ?? null,
        appliedRecipe: params.appliedRecipe ?? null,
        errorMessage: variant.errorMessage,
        safeguards: [
          'The original source remains unchanged; edits are stored as a non-destructive recipe.',
          'A saved recipe is not a rendered artifact until the processor completes a new render.',
          'The developer oversight role can view creator artifacts but cannot modify this recipe.',
        ],
      },
    });
  });

  app.get('/adaptations/:variantId/preview', zValidator('query', z.object({ kind: z.enum(['video', 'thumbnail']).default('video') })), async (c: any) => {
    const actor = c.get('user');
    const variantId = c.req.param('variantId');
    const { kind } = c.req.valid('query');
    const variant = await prisma.videoVariant.findUnique({
      where: { id: variantId },
      select: {
        minioObjectKey: true,
        thumbnailObjectKey: true,
        video: { select: { workspaceId: true } },
      },
    });
    if (!variant) throw new HTTPException(404, { message: 'Adaptation variant not found' });
    await requireSelectedWorkspaceResourceAccess(c, actor, variant.video.workspaceId);

    const objectKey = kind === 'thumbnail' ? variant.thumbnailObjectKey : variant.minioObjectKey;
    if (!objectKey) {
      throw new HTTPException(409, { message: `No ${kind} artifact is available for this adaptation yet` });
    }
    try {
      const expiresInSeconds = 300;
      const url = await createPrivatePreviewUrl({ key: objectKey, expiresInSeconds });
      return c.json({
        data: {
          kind,
          url,
          expiresAt: new Date(Date.now() + expiresInSeconds * 1000).toISOString(),
          safeguards: ['The preview URL is workspace-authorized, short-lived, and does not expose storage credentials.'],
        },
      });
    } catch (error) {
      throw new HTTPException(503, { message: error instanceof Error ? error.message : 'Private artifact preview is temporarily unavailable' });
    }
  });

  app.put('/adaptations/:variantId', zValidator('json', manualAdaptationEditSchema), async (c: any) => {
    const actor = c.get('user');
    const variantId = c.req.param('variantId');
    const edit = c.req.valid('json');
    const variant = await prisma.videoVariant.findUnique({
      where: { id: variantId },
      select: {
        id: true,
        platform: true,
        caption: true,
        minioObjectKey: true,
        generationParams: true,
        video: {
          select: {
            id: true,
            workspaceId: true,
            durationSeconds: true,
            variants: { select: { generationParams: true }, orderBy: { createdAt: 'asc' } },
          },
        },
      },
    });
    if (!variant) throw new HTTPException(404, { message: 'Adaptation variant not found' });
    await requireSelectedCreatorWorkspaceResourceAccess(c, actor, variant.video.workspaceId);

    const priorParams = (variant.generationParams as Record<string, unknown> | null) ?? {};
    const existingRecipe = parseAdaptationRecipe(priorParams.adaptationRecipe) ?? createAutomaticAdaptationRecipe({
      platform: variant.platform as GrowthPlatform,
      sourceVideoId: variant.video.id,
      durationSeconds: variant.video.durationSeconds,
      headline: variant.caption,
    });

    let resolvedEdit = edit;
    if (edit.clipCandidateId) {
      const { scenes, captions } = extractClipAnalysis(variant.video.variants);
      const candidates = createClipCandidates({
        durationSeconds: variant.video.durationSeconds,
        preferredDurationSeconds: existingRecipe.sourceRange.endSeconds - existingRecipe.sourceRange.startSeconds,
        scenes,
        captions,
      });
      const candidate = candidates.find((item) => item.id === edit.clipCandidateId);
      if (!candidate) {
        throw new HTTPException(422, { message: 'The selected clip candidate is no longer valid for this source and platform recipe.' });
      }
      resolvedEdit = {
        ...edit,
        sourceRange: { startSeconds: candidate.startSeconds, endSeconds: candidate.endSeconds },
      };
    }

    let recipe;
    try {
      recipe = applyManualAdaptationEdit(existingRecipe, resolvedEdit);
    } catch (error) {
      throw new HTTPException(422, { message: error instanceof Error ? error.message : 'The requested media edit is invalid' });
    }
    if (variant.video.durationSeconds !== null && recipe.sourceRange.endSeconds > variant.video.durationSeconds) {
      throw new HTTPException(422, { message: 'The selected clip range exceeds the source media duration' });
    }

    const updated = await prisma.videoVariant.update({
      where: { id: variant.id },
      data: {
        status: 'pending',
        completedAt: null,
        errorMessage: null,
        caption: recipe.headline ?? variant.caption,
        generationParams: {
          ...priorParams,
          adaptationRecipe: recipe,
          previousArtifactObjectKey: variant.minioObjectKey,
          renderingBoundary: 'creator_recipe_render_required',
          lastEditedBy: actor.id,
          lastEditedAt: new Date().toISOString(),
          selectedClipCandidateId: edit.clipCandidateId ?? null,
        },
      },
      select: { id: true, status: true, generationParams: true },
    });

    let renderJob;
    try {
      renderJob = await enqueueVariantRendering(updated.id, recipe.provenance.revision);
    } catch {
      await prisma.videoVariant.update({
        where: { id: updated.id },
        data: {
          status: 'failed',
          errorMessage: 'The edit was saved, but the rendering job could not be queued. Retry after the processing service is available.',
          generationParams: {
            ...((updated.generationParams as Record<string, unknown> | null) ?? {}),
            renderingBoundary: 'creator_recipe_render_dispatch_failed',
            renderDispatchFailedAt: new Date().toISOString(),
          },
        },
      });
      throw new HTTPException(503, { message: 'The edit was saved but rendering is temporarily unavailable. Retry when the processing service is available.' });
    }

    return c.json({
      data: {
        variantId: updated.id,
        status: updated.status,
        recipe,
        renderState: 'creator_recipe_render_queued',
        renderJob,
        nextStep: 'The non-destructive edit is saved and queued for rendering. Review the updated artifact after the processor reports it ready, then decide whether to approve it for publishing.',
      },
    });
  });

  app.post('/reach-plan', zValidator('json', planSchema), async (c: any) => {
    const actor = c.get('user');
    const input = c.req.valid('json');
    const video = await prisma.video.findUnique({
      where: { id: input.videoId },
      select: { id: true, workspaceId: true, title: true, status: true },
    });
    if (!video) throw new HTTPException(404, { message: 'Source video not found' });
    await requireSelectedWorkspaceResourceAccess(c, actor, video.workspaceId);
    if (video.status !== 'ready') throw new HTTPException(409, { message: 'Source video must finish processing before a reach plan can be prepared' });
    const activeDestinations = await prisma.socialAccount.count({ where: { workspaceId: video.workspaceId, platform: { in: input.platforms }, isActive: true } });
    return c.json({ data: buildReachPlan({ sourceTitle: video.title, platforms: input.platforms as ('tiktok' | 'instagram' | 'youtube')[], objective: input.objective as GrowthObjective, activeDestinations }) });
  });

  app.get('/readiness/:videoId', async (c: any) => {
    const actor = c.get('user');
    const videoId = c.req.param('videoId');

    const video = await prisma.video.findUnique({
      where: { id: videoId },
      select: { id: true, workspaceId: true, status: true },
    });

    if (!video) {
      throw new HTTPException(404, { message: 'Source video not found' });
    }

    await requireSelectedWorkspaceResourceAccess(c, actor, video.workspaceId);

    const [connectedDestinations, variants] = await Promise.all([
      prisma.socialAccount.count({ where: { workspaceId: video.workspaceId, isActive: true } }),
      prisma.videoVariant.findMany({
        where: { videoId: video.id },
        select: {
          status: true,
          scheduledPosts: { select: { status: true, retryCount: true, errorMessage: true } },
        },
      }),
    ]);

    const readiness = assessCreatorWorkflowReadiness({
      sourceStatus: video.status,
      connectedDestinations,
      preparedVariants: variants.filter((variant: { status: string }) => variant.status === 'ready').length,
      failedVariants: variants.filter((variant: { status: string }) => variant.status === 'failed').length,
      scheduledPosts: variants.flatMap((variant: { scheduledPosts: ReadinessScheduledPost[] }) => variant.scheduledPosts),
    });

    return c.json({ data: { sourceVideoId: video.id, ...readiness } });
  });

  app.get('/learning-signal/:videoId', zValidator('query', learningQuerySchema), async (c: any) => {
    const actor = c.get('user');
    const videoId = c.req.param('videoId');
    const query = c.req.valid('query');

    const video = await prisma.video.findUnique({
      where: { id: videoId },
      select: { id: true, workspaceId: true },
    });

    if (!video) {
      throw new HTTPException(404, { message: 'Source video not found' });
    }

    await requireSelectedWorkspaceResourceAccess(c, actor, video.workspaceId);

    const variants = await prisma.videoVariant.findMany({
      where: { videoId: video.id },
      select: {
        id: true,
        metrics: {
          select: {
            views: true,
            likes: true,
            comments: true,
            shares: true,
            saves: true,
            followerGain: true,
            completionRate: true,
          },
        },
      },
    });

    const variantIds = variants.map((variant: { id: string }) => variant.id);
    const baselineMetrics = await prisma.postMetric.findMany({
      where: {
        workspaceId: video.workspaceId,
        ...(variantIds.length > 0 ? { variantId: { notIn: variantIds } } : {}),
      },
      select: {
        views: true,
        likes: true,
        comments: true,
        shares: true,
        saves: true,
        followerGain: true,
        completionRate: true,
      },
      orderBy: { recordedAt: 'desc' },
      take: 100,
    });

    const experimentMetrics: LearningRouteMetric[] = variants.flatMap((variant: { metrics: LearningRouteMetric[] }) => variant.metrics);
    const learning = evaluateLearningSignal({
      objective: query.objective as GrowthObjective,
      experiment: experimentMetrics,
      baseline: baselineMetrics,
    });

    return c.json({
      data: {
        sourceVideoId: video.id,
        ...learning,
      },
    });
  });

  app.get('/scorecard/:videoId', zValidator('query', learningQuerySchema), async (c: any) => {
    const actor = c.get('user');
    const videoId = c.req.param('videoId');
    const query = c.req.valid('query');
    const video = await prisma.video.findUnique({ where: { id: videoId }, select: { id: true, workspaceId: true } });
    if (!video) throw new HTTPException(404, { message: 'Source video not found' });
    await requireSelectedWorkspaceResourceAccess(c, actor, video.workspaceId);

    const variants = await prisma.videoVariant.findMany({
      where: { videoId: video.id },
      select: {
        id: true,
        platform: true,
        metrics: { select: { scheduledPostId: true, variantId: true, platform: true, recordedAt: true, importedAt: true, provenance: true, views: true, likes: true, comments: true, shares: true, saves: true, followerGain: true, completionRate: true } },
      },
    });
    const variantIds = variants.map((variant: { id: string }) => variant.id);
    const baseline = await prisma.postMetric.findMany({
      where: { workspaceId: video.workspaceId, ...(variantIds.length ? { variantId: { notIn: variantIds } } : {}) },
      select: { scheduledPostId: true, variantId: true, platform: true, recordedAt: true, views: true, likes: true, comments: true, shares: true, saves: true, followerGain: true, completionRate: true },
      orderBy: { recordedAt: 'desc' },
      take: 100,
    });
    const latestMetricByPost = new Map<string, { scheduledPostId: string; platform: string; recordedAt: Date; importedAt: Date | null; provenance: unknown }>();
    for (const metric of variants.flatMap((variant: { metrics: ScorecardRouteMetric[] }) => variant.metrics)) {
      const current = latestMetricByPost.get(metric.scheduledPostId);
      if (!current || metric.recordedAt > current.recordedAt) latestMetricByPost.set(metric.scheduledPostId, metric);
    }
    const metricFreshnessSummary = [...latestMetricByPost.values()].map((metric) => ({
      scheduledPostId: metric.scheduledPostId,
      platform: metric.platform,
      observedAt: metric.recordedAt,
      importedAt: metric.importedAt,
      provenance: metric.provenance,
      ...metricFreshness(metric.recordedAt, metric.importedAt ?? metric.recordedAt),
    }));
    const freshnessCounts: Record<'fresh' | 'aging' | 'stale', number> = { fresh: 0, aging: 0, stale: 0 };
    for (const metric of metricFreshnessSummary) freshnessCounts[metric.state as 'fresh' | 'aging' | 'stale'] += 1;
    return c.json({ data: { sourceVideoId: video.id, ...buildExperimentScorecard({ objective: query.objective as 'views' | 'engagement' | 'followers' | 'retention', variants, baseline }), metricFreshness: { observations: metricFreshnessSummary, counts: freshnessCounts } } });
  });

  return app;
}
