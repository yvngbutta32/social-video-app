CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- CreateEnum
CREATE TYPE "UserRole" AS ENUM ('owner', 'admin', 'editor', 'viewer', 'creator');

-- CreateEnum
CREATE TYPE "WorkspacePlan" AS ENUM ('free', 'pro', 'agency', 'enterprise');

-- CreateEnum
CREATE TYPE "VideoStatus" AS ENUM ('uploading', 'processing', 'ready', 'failed', 'archived');

-- CreateEnum
CREATE TYPE "VariantStatus" AS ENUM ('pending', 'generating', 'ready', 'failed');

-- CreateEnum
CREATE TYPE "PostStatus" AS ENUM ('draft', 'scheduled', 'posting', 'posted', 'failed', 'cancelled');

-- CreateEnum
CREATE TYPE "PublishAttemptStatus" AS ENUM ('queued', 'attempting', 'succeeded', 'retry_scheduled', 'dead_lettered', 'cancelled');

-- CreateEnum
CREATE TYPE "Platform" AS ENUM ('tiktok', 'instagram', 'youtube', 'facebook', 'x', 'linkedin');

-- CreateEnum
CREATE TYPE "ABTestStatus" AS ENUM ('draft', 'running', 'paused', 'completed', 'stopped');

-- CreateEnum
CREATE TYPE "TrendSource" AS ENUM ('rss', 'reddit', 'youtube', 'instagram', 'google_trends', 'tiktok_creative');

-- CreateEnum
CREATE TYPE "CreatorTier" AS ENUM ('BETA', 'PRO', 'VIP');

-- CreateEnum
CREATE TYPE "InviteStatus" AS ENUM ('PENDING', 'USED', 'EXPIRED', 'REVOKED');

-- CreateEnum
CREATE TYPE "MirrorStatus" AS ENUM ('PENDING', 'PROCESSING', 'COMPLETED', 'FAILED');

-- CreateEnum
CREATE TYPE "DeliveryDestination" AS ENUM ('MINIO', 'S3', 'GDRIVE', 'ONEDRIVE', 'EMAIL', 'LOCAL');

-- CreateEnum
CREATE TYPE "DeliveryStatus" AS ENUM ('PENDING', 'PROCESSING', 'COMPLETED', 'FAILED');

-- CreateEnum
CREATE TYPE "ab_test_status" AS ENUM ('running', 'completed', 'stopped');

-- CreateEnum
CREATE TYPE "platform" AS ENUM ('tiktok', 'instagram', 'youtube', 'facebook', 'x', 'linkedin');

-- CreateEnum
CREATE TYPE "post_status" AS ENUM ('draft', 'scheduled', 'posting', 'posted', 'failed', 'cancelled');

-- CreateEnum
CREATE TYPE "trend_source" AS ENUM ('rss', 'reddit', 'youtube', 'google_trends', 'tiktok_creative');

-- CreateEnum
CREATE TYPE "user_role" AS ENUM ('owner', 'admin', 'editor', 'viewer');

-- CreateEnum
CREATE TYPE "variant_status" AS ENUM ('pending', 'generating', 'ready', 'failed');

-- CreateEnum
CREATE TYPE "video_status" AS ENUM ('uploading', 'processing', 'ready', 'failed', 'archived');

-- CreateEnum
CREATE TYPE "workspace_plan" AS ENUM ('free', 'pro', 'agency', 'enterprise');

-- CreateTable
CREATE TABLE "users" (
    "id" TEXT NOT NULL,
    "email" TEXT NOT NULL,
    "password_hash" TEXT NOT NULL,
    "name" TEXT,
    "avatar_url" TEXT,
    "timezone" TEXT NOT NULL DEFAULT 'UTC',
    "locale" TEXT NOT NULL DEFAULT 'en',
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,
    "last_login_at" TIMESTAMP(3),
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "emailVerified" BOOLEAN NOT NULL DEFAULT false,
    "role" "UserRole" NOT NULL DEFAULT 'viewer',
    "used_invite_code_id" TEXT,

    CONSTRAINT "users_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "workspaces" (
    "id" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "slug" TEXT NOT NULL,
    "owner_id" TEXT NOT NULL,
    "settings" JSONB NOT NULL DEFAULT '{}',
    "branding" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,
    "plan" "WorkspacePlan" NOT NULL DEFAULT 'free',

    CONSTRAINT "workspaces_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "workspace_members" (
    "id" TEXT NOT NULL,
    "workspace_id" TEXT NOT NULL,
    "user_id" TEXT NOT NULL,
    "invited_by" TEXT,
    "invited_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "joined_at" TIMESTAMP(3),
    "role" "UserRole" NOT NULL DEFAULT 'viewer',

    CONSTRAINT "workspace_members_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "social_accounts" (
    "id" TEXT NOT NULL,
    "workspace_id" TEXT NOT NULL,
    "platform_user_id" TEXT NOT NULL,
    "username" TEXT,
    "display_name" TEXT,
    "avatar_url" TEXT,
    "access_token_encrypted" TEXT NOT NULL,
    "refresh_token_encrypted" TEXT,
    "token_expires_at" TIMESTAMP(3),
    "metadata" JSONB NOT NULL DEFAULT '{}',
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "is_business_account" BOOLEAN NOT NULL DEFAULT false,
    "follower_count" INTEGER NOT NULL DEFAULT 0,
    "connected_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,
    "last_sync_at" TIMESTAMP(3),
    "platform" "Platform" NOT NULL,
    "scopes" JSONB NOT NULL DEFAULT '[]',

    CONSTRAINT "social_accounts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "videos" (
    "id" TEXT NOT NULL,
    "workspace_id" TEXT NOT NULL,
    "uploaded_by" TEXT NOT NULL,
    "title" TEXT,
    "description" TEXT,
    "original_filename" TEXT,
    "minio_object_key" TEXT NOT NULL,
    "minio_bucket" TEXT NOT NULL DEFAULT 'videos',
    "duration_seconds" DOUBLE PRECISION,
    "width" INTEGER,
    "height" INTEGER,
    "fps" DOUBLE PRECISION,
    "file_size_bytes" BIGINT,
    "mime_type" TEXT,
    "metadata" JSONB NOT NULL DEFAULT '{}',
    "transcript" TEXT,
    "transcript_language" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,
    "processed_at" TIMESTAMP(3),
    "status" "VideoStatus" NOT NULL DEFAULT 'uploading',

    CONSTRAINT "videos_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "video_variants" (
    "id" TEXT NOT NULL,
    "video_id" TEXT NOT NULL,
    "variant_type" TEXT NOT NULL,
    "aspect_ratio" TEXT NOT NULL,
    "hook_id" TEXT,
    "hook_text" TEXT,
    "caption" TEXT,
    "thumbnail_object_key" TEXT,
    "minio_object_key" TEXT,
    "duration_seconds" DOUBLE PRECISION,
    "width" INTEGER,
    "height" INTEGER,
    "file_size_bytes" BIGINT,
    "generation_params" JSONB NOT NULL DEFAULT '{}',
    "error_message" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "completed_at" TIMESTAMP(3),
    "platform" "Platform" NOT NULL,
    "hashtags" JSONB NOT NULL DEFAULT '[]',
    "status" "VariantStatus" NOT NULL DEFAULT 'pending',
    "social_account_id" TEXT,

    CONSTRAINT "video_variants_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "hooks" (
    "id" TEXT NOT NULL,
    "workspace_id" TEXT NOT NULL,
    "video_id" TEXT,
    "niche" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "metadata" JSONB NOT NULL DEFAULT '{}',
    "name" TEXT NOT NULL,
    "text" TEXT NOT NULL,
    "type" TEXT NOT NULL,
    "hook_type" TEXT,
    "hook_text" TEXT,
    "template_used" TEXT,
    "ai_model" TEXT,
    "viral_score" DOUBLE PRECISION,
    "updated_at" TIMESTAMP(3) NOT NULL,
    "platform" "Platform",

    CONSTRAINT "hooks_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "scheduled_posts" (
    "id" TEXT NOT NULL,
    "workspace_id" TEXT NOT NULL,
    "variant_id" TEXT NOT NULL,
    "social_account_id" TEXT NOT NULL,
    "scheduled_at" TIMESTAMP(3) NOT NULL,
    "posted_at" TIMESTAMP(3),
    "platform_post_id" TEXT,
    "error_message" TEXT,
    "retry_count" INTEGER NOT NULL DEFAULT 0,
    "creator_approved_at" TIMESTAMP(3),
    "creator_approved_by" TEXT,
    "idempotency_key" TEXT,
    "last_attempt_at" TIMESTAMP(3),
    "next_attempt_at" TIMESTAMP(3),
    "dead_lettered_at" TIMESTAMP(3),
    "ab_test_id" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,
    "ab_test_variant" TEXT,
    "metadata" JSONB NOT NULL DEFAULT '{}',
    "platform_url" TEXT,
    "status" "PostStatus" NOT NULL DEFAULT 'draft',

    CONSTRAINT "scheduled_posts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "publishing_attempts" (
    "id" TEXT NOT NULL,
    "scheduled_post_id" TEXT NOT NULL,
    "workspace_id" TEXT NOT NULL,
    "idempotency_key" TEXT NOT NULL,
    "attempt_number" INTEGER NOT NULL,
    "status" "PublishAttemptStatus" NOT NULL DEFAULT 'queued',
    "requested_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "started_at" TIMESTAMP(3),
    "completed_at" TIMESTAMP(3),
    "next_attempt_at" TIMESTAMP(3),
    "response_status" INTEGER,
    "error_code" TEXT,
    "error_message" TEXT,
    "metadata" JSONB NOT NULL DEFAULT '{}',

    CONSTRAINT "publishing_attempts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ab_tests" (
    "id" TEXT NOT NULL,
    "workspace_id" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "hypothesis" TEXT,
    "test_type" TEXT NOT NULL,
    "confidence_level" DOUBLE PRECISION NOT NULL DEFAULT 0.95,
    "minimum_detectable_effect" DOUBLE PRECISION NOT NULL DEFAULT 0.1,
    "traffic_split" JSONB NOT NULL DEFAULT '{}',
    "winner_variant_id" TEXT,
    "started_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "completed_at" TIMESTAMP(3),
    "results" JSONB NOT NULL DEFAULT '{}',
    "metadata" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "status" "ABTestStatus" NOT NULL DEFAULT 'draft',

    CONSTRAINT "ab_tests_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "post_metrics" (
    "id" UUID NOT NULL DEFAULT uuid_generate_v4(),
    "scheduled_post_id" UUID NOT NULL,
    "workspace_id" UUID NOT NULL,
    "platform" "platform" NOT NULL,
    "recorded_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "views" BIGINT DEFAULT 0,
    "likes" BIGINT DEFAULT 0,
    "comments" BIGINT DEFAULT 0,
    "shares" BIGINT DEFAULT 0,
    "saves" BIGINT DEFAULT 0,
    "clicks" BIGINT DEFAULT 0,
    "reach" BIGINT DEFAULT 0,
    "impressions" BIGINT DEFAULT 0,
    "watch_time_seconds" BIGINT DEFAULT 0,
    "avg_watch_time" DECIMAL(10,2),
    "completion_rate" DECIMAL(5,4),
    "follower_gain" INTEGER DEFAULT 0,
    "profile_visits" BIGINT DEFAULT 0,
    "engagement_rate" DECIMAL(8,4),
    "metadata" JSONB DEFAULT '{}',
    "ingestion_key" TEXT,
    "provenance" JSONB DEFAULT '{}',
    "imported_at" TIMESTAMPTZ(6),
    "variant_id" TEXT,

    CONSTRAINT "post_metrics_pkey" PRIMARY KEY ("id","recorded_at")
);

-- CreateTable
CREATE TABLE "retention_curves" (
    "id" TEXT NOT NULL,
    "scheduled_post_id" TEXT NOT NULL,
    "workspace_id" TEXT NOT NULL,
    "platform" "Platform" NOT NULL,
    "percentile_10" DOUBLE PRECISION,
    "percentile_25" DOUBLE PRECISION,
    "percentile_50" DOUBLE PRECISION,
    "percentile_75" DOUBLE PRECISION,
    "percentile_90" DOUBLE PRECISION,
    "drop_off_points" JSONB NOT NULL DEFAULT '[]',
    "calculated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "retention_curves_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "revenue_events" (
    "id" UUID NOT NULL DEFAULT uuid_generate_v4(),
    "workspace_id" UUID NOT NULL,
    "source" VARCHAR(50) NOT NULL,
    "amount_cents" INTEGER NOT NULL,
    "currency" VARCHAR(3) DEFAULT 'USD',
    "recorded_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "metadata" JSONB DEFAULT '{}',

    CONSTRAINT "revenue_events_pkey" PRIMARY KEY ("id","recorded_at")
);

-- CreateTable
CREATE TABLE "trend_signals" (
    "id" TEXT NOT NULL,
    "source" "TrendSource" NOT NULL,
    "source_id" TEXT NOT NULL,
    "niche" TEXT,
    "keywords" JSONB NOT NULL DEFAULT '[]',
    "title" TEXT,
    "url" TEXT,
    "velocity_score" DOUBLE PRECISION,
    "volume_score" DOUBLE PRECISION,
    "relevance_score" DOUBLE PRECISION,
    "competition_score" DOUBLE PRECISION,
    "brand_safety_score" DOUBLE PRECISION,
    "composite_score" DOUBLE PRECISION,
    "metadata" JSONB NOT NULL DEFAULT '{}',
    "detected_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expires_at" TIMESTAMP(3),

    CONSTRAINT "trend_signals_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "trend_suggestions" (
    "id" UUID NOT NULL DEFAULT uuid_generate_v4(),
    "workspace_id" UUID NOT NULL,
    "source" "trend_source" NOT NULL,
    "source_id" VARCHAR(255),
    "title" TEXT NOT NULL,
    "description" TEXT,
    "niche" VARCHAR(100),
    "platform" "platform",
    "keywords" TEXT[],
    "viral_potential" DECIMAL(4,3),
    "trend_velocity" DECIMAL(6,3),
    "raw_data" JSONB DEFAULT '{}',
    "fetched_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expires_at" TIMESTAMPTZ(6),

    CONSTRAINT "trend_suggestions_pkey" PRIMARY KEY ("id","fetched_at")
);

-- CreateTable
CREATE TABLE "performance_patterns" (
    "id" UUID NOT NULL DEFAULT uuid_generate_v4(),
    "workspace_id" UUID NOT NULL,
    "pattern_type" VARCHAR(50) NOT NULL,
    "pattern_data" JSONB NOT NULL,
    "confidence" DECIMAL(4,3) NOT NULL,
    "sample_size" INTEGER NOT NULL,
    "discovered_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "valid_until" TIMESTAMPTZ(6),

    CONSTRAINT "performance_patterns_pkey" PRIMARY KEY ("id","discovered_at")
);

-- CreateTable
CREATE TABLE "viral_predictions" (
    "id" UUID NOT NULL DEFAULT uuid_generate_v4(),
    "workspace_id" UUID NOT NULL,
    "video_id" UUID,
    "variant_id" UUID,
    "prediction_type" VARCHAR(50) NOT NULL,
    "predicted_value" DECIMAL(10,3),
    "confidence_interval" JSONB,
    "model_version" VARCHAR(50),
    "features" JSONB DEFAULT '{}',
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "viral_predictions_pkey" PRIMARY KEY ("id","created_at")
);

-- CreateTable
CREATE TABLE "usage_events" (
    "id" UUID NOT NULL DEFAULT uuid_generate_v4(),
    "workspace_id" UUID NOT NULL,
    "user_id" UUID,
    "event_type" VARCHAR(50) NOT NULL,
    "resource_type" VARCHAR(50),
    "resource_id" UUID,
    "properties" JSONB DEFAULT '{}',
    "recorded_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "usage_events_pkey" PRIMARY KEY ("id","recorded_at")
);

-- CreateTable
CREATE TABLE "subscriptions" (
    "id" TEXT NOT NULL,
    "workspace_id" TEXT NOT NULL,
    "stripe_customer_id" TEXT,
    "stripe_subscription_id" TEXT,
    "stripe_price_id" TEXT,
    "status" TEXT,
    "current_period_start" TIMESTAMP(3),
    "current_period_end" TIMESTAMP(3),
    "cancel_at_period_end" BOOLEAN NOT NULL DEFAULT false,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "subscriptions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "webhooks" (
    "id" TEXT NOT NULL,
    "workspace_id" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "url" TEXT NOT NULL,
    "events" JSONB NOT NULL DEFAULT '[]',
    "secret" TEXT NOT NULL,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "retry_policy" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "webhooks_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "webhook_deliveries" (
    "id" TEXT NOT NULL,
    "webhook_id" TEXT NOT NULL,
    "event" TEXT NOT NULL,
    "payload" JSONB NOT NULL,
    "response_status" INTEGER NOT NULL DEFAULT 0,
    "response_body" TEXT,
    "success" BOOLEAN NOT NULL DEFAULT false,
    "retry_count" INTEGER NOT NULL DEFAULT 0,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "webhook_deliveries_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "invite_codes" (
    "id" TEXT NOT NULL,
    "code" TEXT NOT NULL,
    "email" TEXT NOT NULL,
    "workspace_id" TEXT,
    "role" "UserRole" NOT NULL DEFAULT 'creator',
    "status" "InviteStatus" NOT NULL DEFAULT 'PENDING',
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "maxUses" INTEGER NOT NULL DEFAULT 1,
    "usedCount" INTEGER NOT NULL DEFAULT 0,
    "createdById" TEXT NOT NULL,
    "usedById" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "usedAt" TIMESTAMP(3),

    CONSTRAINT "invite_codes_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "creator_profiles" (
    "id" TEXT NOT NULL,
    "user_id" TEXT NOT NULL,
    "handle" TEXT NOT NULL,
    "display_name" TEXT,
    "niche" TEXT NOT NULL,
    "bio" TEXT,
    "tier" "CreatorTier" NOT NULL DEFAULT 'BETA',
    "folder_path" TEXT NOT NULL,
    "auto_mirror" BOOLEAN NOT NULL DEFAULT true,
    "mirror_config" JSONB NOT NULL DEFAULT '{}',
    "settings" JSONB NOT NULL DEFAULT '{}',
    "metrics" JSONB NOT NULL DEFAULT '{}',
    "last_active_at" TIMESTAMP(3),
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "creator_profiles_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "content_mirrors" (
    "id" TEXT NOT NULL,
    "creator_id" TEXT NOT NULL,
    "original_video_id" TEXT NOT NULL,
    "variant_ids" JSONB NOT NULL DEFAULT '[]',
    "archive_path" TEXT NOT NULL,
    "mirror_status" "MirrorStatus" NOT NULL DEFAULT 'PENDING',
    "checksum" TEXT NOT NULL,
    "sizeBytes" BIGINT NOT NULL,
    "metadata" JSONB NOT NULL DEFAULT '{}',
    "delivery_status" "DeliveryStatus" NOT NULL DEFAULT 'PENDING',
    "delivery_path" TEXT,
    "delivered_at" TIMESTAMP(3),
    "error" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "completed_at" TIMESTAMP(3),

    CONSTRAINT "content_mirrors_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "delivery_configs" (
    "id" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "destination" "DeliveryDestination" NOT NULL,
    "config" JSONB NOT NULL,
    "schedule" TEXT NOT NULL,
    "enabled" BOOLEAN NOT NULL DEFAULT true,
    "last_run" TIMESTAMP(3),
    "next_run" TIMESTAMP(3),
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "delivery_configs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "delivery_logs" (
    "id" TEXT NOT NULL,
    "mirror_id" TEXT NOT NULL,
    "config_id" TEXT NOT NULL,
    "destination" "DeliveryDestination" NOT NULL,
    "status" "DeliveryStatus" NOT NULL,
    "file_path" TEXT,
    "size" BIGINT,
    "checksum" TEXT,
    "url" TEXT,
    "error" TEXT,
    "metadata" JSONB,
    "retry_count" INTEGER NOT NULL DEFAULT 0,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "delivery_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "creator_algorithm_profiles" (
    "id" TEXT NOT NULL,
    "creator_id" TEXT NOT NULL,
    "optimal_hook_types" JSONB NOT NULL DEFAULT '[]',
    "optimal_post_times" JSONB NOT NULL DEFAULT '{}',
    "optimal_duration" JSONB NOT NULL DEFAULT '{}',
    "retention_pattern" JSONB NOT NULL DEFAULT '{}',
    "engagement_weights" JSONB NOT NULL DEFAULT '{}',
    "viral_velocity_threshold" DOUBLE PRECISION NOT NULL DEFAULT 0,
    "platform_weights" JSONB NOT NULL DEFAULT '{}',
    "content_pillars" JSONB NOT NULL DEFAULT '[]',
    "audience_insights" JSONB NOT NULL DEFAULT '{}',
    "last_trained_at" TIMESTAMP(3),
    "training_data_points" INTEGER NOT NULL DEFAULT 0,
    "model_version" TEXT NOT NULL DEFAULT '1.0',
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "creator_algorithm_profiles_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "retention_analyses" (
    "id" TEXT NOT NULL,
    "scheduled_post_id" TEXT NOT NULL,
    "workspace_id" TEXT NOT NULL,
    "creator_id" TEXT NOT NULL,
    "platform" "Platform" NOT NULL,
    "scene_data" JSONB NOT NULL,
    "drop_off_points" JSONB NOT NULL,
    "hook_effectiveness" DOUBLE PRECISION,
    "optimal_cut_points" JSONB NOT NULL,
    "analyzed_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "retention_analyses_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "engagement_velocities" (
    "id" TEXT NOT NULL,
    "scheduled_post_id" TEXT NOT NULL,
    "workspace_id" TEXT NOT NULL,
    "creator_id" TEXT NOT NULL,
    "platform" "Platform" NOT NULL,
    "velocity_score" DOUBLE PRECISION NOT NULL,
    "acceleration_score" DOUBLE PRECISION NOT NULL,
    "viral_probability" DOUBLE PRECISION NOT NULL,
    "time_window_minutes" INTEGER NOT NULL,
    "calculated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "engagement_velocities_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "platform_ranking_factors" (
    "id" TEXT NOT NULL,
    "platform" "Platform" NOT NULL,
    "niche" TEXT,
    "factor_weights" JSONB NOT NULL,
    "sample_size" INTEGER NOT NULL,
    "confidence" DOUBLE PRECISION NOT NULL,
    "discovered_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "valid_until" TIMESTAMP(3),

    CONSTRAINT "platform_ranking_factors_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "admin_audit_logs" (
    "id" TEXT NOT NULL,
    "admin_id" TEXT NOT NULL,
    "action" TEXT NOT NULL,
    "resource_type" TEXT,
    "resource_id" TEXT,
    "metadata" JSONB NOT NULL,
    "ip_address" TEXT,
    "user_agent" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "admin_audit_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "audit_logs" (
    "id" UUID NOT NULL DEFAULT uuid_generate_v4(),
    "workspace_id" UUID,
    "user_id" UUID,
    "action" VARCHAR(100) NOT NULL,
    "resource_type" VARCHAR(50),
    "resource_id" UUID,
    "old_values" JSONB,
    "new_values" JSONB,
    "ip_address" INET,
    "user_agent" TEXT,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "audit_logs_pkey" PRIMARY KEY ("id","created_at")
);

-- CreateIndex
CREATE UNIQUE INDEX "users_email_key" ON "users"("email");

-- CreateIndex
CREATE UNIQUE INDEX "users_used_invite_code_id_key" ON "users"("used_invite_code_id");

-- CreateIndex
CREATE INDEX "users_email_idx" ON "users"("email");

-- CreateIndex
CREATE INDEX "users_is_active_idx" ON "users"("is_active");

-- CreateIndex
CREATE INDEX "users_role_idx" ON "users"("role");

-- CreateIndex
CREATE INDEX "idx_users_email" ON "users"("email");

-- CreateIndex
CREATE UNIQUE INDEX "workspaces_slug_key" ON "workspaces"("slug");

-- CreateIndex
CREATE INDEX "workspaces_owner_id_idx" ON "workspaces"("owner_id");

-- CreateIndex
CREATE INDEX "workspaces_slug_idx" ON "workspaces"("slug");

-- CreateIndex
CREATE INDEX "idx_workspaces_owner" ON "workspaces"("owner_id");

-- CreateIndex
CREATE INDEX "idx_workspaces_slug" ON "workspaces"("slug");

-- CreateIndex
CREATE INDEX "workspace_members_workspace_id_idx" ON "workspace_members"("workspace_id");

-- CreateIndex
CREATE INDEX "workspace_members_user_id_idx" ON "workspace_members"("user_id");

-- CreateIndex
CREATE INDEX "idx_ws_members_user" ON "workspace_members"("user_id");

-- CreateIndex
CREATE INDEX "idx_ws_members_workspace" ON "workspace_members"("workspace_id");

-- CreateIndex
CREATE UNIQUE INDEX "workspace_members_workspace_id_user_id_key" ON "workspace_members"("workspace_id", "user_id");

-- CreateIndex
CREATE INDEX "social_accounts_workspace_id_idx" ON "social_accounts"("workspace_id");

-- CreateIndex
CREATE INDEX "social_accounts_platform_idx" ON "social_accounts"("platform");

-- CreateIndex
CREATE INDEX "idx_social_accounts_platform" ON "social_accounts"("platform");

-- CreateIndex
CREATE INDEX "idx_social_accounts_workspace" ON "social_accounts"("workspace_id");

-- CreateIndex
CREATE UNIQUE INDEX "social_accounts_workspace_id_platform_platform_user_id_key" ON "social_accounts"("workspace_id", "platform", "platform_user_id");

-- CreateIndex
CREATE INDEX "videos_workspace_id_idx" ON "videos"("workspace_id");

-- CreateIndex
CREATE INDEX "videos_status_idx" ON "videos"("status");

-- CreateIndex
CREATE INDEX "videos_created_at_idx" ON "videos"("created_at" DESC);

-- CreateIndex
CREATE INDEX "idx_videos_created" ON "videos"("created_at" DESC);

-- CreateIndex
CREATE INDEX "idx_videos_status" ON "videos"("status");

-- CreateIndex
CREATE INDEX "idx_videos_workspace" ON "videos"("workspace_id");

-- CreateIndex
CREATE INDEX "video_variants_video_id_idx" ON "video_variants"("video_id");

-- CreateIndex
CREATE INDEX "video_variants_platform_idx" ON "video_variants"("platform");

-- CreateIndex
CREATE INDEX "video_variants_status_idx" ON "video_variants"("status");

-- CreateIndex
CREATE INDEX "idx_variants_platform" ON "video_variants"("platform");

-- CreateIndex
CREATE INDEX "idx_variants_status" ON "video_variants"("status");

-- CreateIndex
CREATE INDEX "idx_variants_video" ON "video_variants"("video_id");

-- CreateIndex
CREATE INDEX "hooks_workspace_id_idx" ON "hooks"("workspace_id");

-- CreateIndex
CREATE INDEX "hooks_type_idx" ON "hooks"("type");

-- CreateIndex
CREATE INDEX "hooks_platform_idx" ON "hooks"("platform");

-- CreateIndex
CREATE INDEX "idx_hooks_niche_platform" ON "hooks"("niche", "platform");

-- CreateIndex
CREATE INDEX "idx_hooks_video" ON "hooks"("video_id");

-- CreateIndex
CREATE INDEX "idx_hooks_workspace" ON "hooks"("workspace_id");

-- CreateIndex
CREATE INDEX "scheduled_posts_workspace_id_idx" ON "scheduled_posts"("workspace_id");

-- CreateIndex
CREATE INDEX "scheduled_posts_variant_id_idx" ON "scheduled_posts"("variant_id");

-- CreateIndex
CREATE INDEX "scheduled_posts_social_account_id_idx" ON "scheduled_posts"("social_account_id");

-- CreateIndex
CREATE INDEX "scheduled_posts_ab_test_id_idx" ON "scheduled_posts"("ab_test_id");

-- CreateIndex
CREATE INDEX "scheduled_posts_status_idx" ON "scheduled_posts"("status");

-- CreateIndex
CREATE INDEX "scheduled_posts_scheduled_at_idx" ON "scheduled_posts"("scheduled_at");

-- CreateIndex
CREATE INDEX "idx_scheduled_status" ON "scheduled_posts"("status");

-- CreateIndex
CREATE INDEX "idx_scheduled_time" ON "scheduled_posts"("scheduled_at");

-- CreateIndex
CREATE INDEX "idx_scheduled_variant" ON "scheduled_posts"("variant_id");

-- CreateIndex
CREATE INDEX "idx_scheduled_workspace" ON "scheduled_posts"("workspace_id");

-- CreateIndex
CREATE UNIQUE INDEX "scheduled_posts_workspace_id_idempotency_key_key" ON "scheduled_posts"("workspace_id", "idempotency_key");

-- CreateIndex
CREATE INDEX "publishing_attempts_workspace_id_status_requested_at_idx" ON "publishing_attempts"("workspace_id", "status", "requested_at" DESC);

-- CreateIndex
CREATE INDEX "publishing_attempts_scheduled_post_id_requested_at_idx" ON "publishing_attempts"("scheduled_post_id", "requested_at" DESC);

-- CreateIndex
CREATE UNIQUE INDEX "publishing_attempts_scheduled_post_id_attempt_number_key" ON "publishing_attempts"("scheduled_post_id", "attempt_number");

-- CreateIndex
CREATE UNIQUE INDEX "publishing_attempts_workspace_id_idempotency_key_key" ON "publishing_attempts"("workspace_id", "idempotency_key");

-- CreateIndex
CREATE INDEX "ab_tests_workspace_id_idx" ON "ab_tests"("workspace_id");

-- CreateIndex
CREATE INDEX "ab_tests_status_idx" ON "ab_tests"("status");

-- CreateIndex
CREATE INDEX "idx_ab_tests_status" ON "ab_tests"("status");

-- CreateIndex
CREATE INDEX "idx_ab_tests_workspace" ON "ab_tests"("workspace_id");

-- CreateIndex
CREATE INDEX "post_metrics_scheduled_post_id_recorded_at_idx" ON "post_metrics"("scheduled_post_id", "recorded_at" DESC);

-- CreateIndex
CREATE INDEX "post_metrics_workspace_id_recorded_at_idx" ON "post_metrics"("workspace_id", "recorded_at" DESC);

-- CreateIndex
CREATE INDEX "post_metrics_platform_recorded_at_idx" ON "post_metrics"("platform", "recorded_at" DESC);

-- CreateIndex
CREATE INDEX "idx_post_metrics_platform" ON "post_metrics"("platform", "recorded_at" DESC);

-- CreateIndex
CREATE INDEX "idx_post_metrics_post" ON "post_metrics"("scheduled_post_id", "recorded_at" DESC);

-- CreateIndex
CREATE INDEX "idx_post_metrics_workspace" ON "post_metrics"("workspace_id", "recorded_at" DESC);

-- CreateIndex
CREATE UNIQUE INDEX "uq_post_metrics_ingestion" ON "post_metrics"("scheduled_post_id", "ingestion_key");

-- CreateIndex
CREATE INDEX "retention_curves_scheduled_post_id_idx" ON "retention_curves"("scheduled_post_id");

-- CreateIndex
CREATE INDEX "idx_retention_post" ON "retention_curves"("scheduled_post_id");

-- CreateIndex
CREATE INDEX "trend_signals_niche_detected_at_idx" ON "trend_signals"("niche", "detected_at" DESC);

-- CreateIndex
CREATE INDEX "trend_signals_composite_score_idx" ON "trend_signals"("composite_score" DESC);

-- CreateIndex
CREATE INDEX "trend_signals_source_detected_at_idx" ON "trend_signals"("source", "detected_at" DESC);

-- CreateIndex
CREATE INDEX "idx_trends_composite" ON "trend_signals"("composite_score" DESC);

-- CreateIndex
CREATE INDEX "idx_trends_niche" ON "trend_signals"("niche", "detected_at" DESC);

-- CreateIndex
CREATE INDEX "idx_trends_source" ON "trend_signals"("source", "detected_at" DESC);

-- CreateIndex
CREATE INDEX "viral_predictions_variant_id_idx" ON "viral_predictions"("variant_id");

-- CreateIndex
CREATE INDEX "idx_predictions_variant" ON "viral_predictions"("variant_id");

-- CreateIndex
CREATE INDEX "subscriptions_workspace_id_idx" ON "subscriptions"("workspace_id");

-- CreateIndex
CREATE INDEX "subscriptions_stripe_subscription_id_idx" ON "subscriptions"("stripe_subscription_id");

-- CreateIndex
CREATE INDEX "idx_subscriptions_stripe" ON "subscriptions"("stripe_subscription_id");

-- CreateIndex
CREATE INDEX "idx_subscriptions_workspace" ON "subscriptions"("workspace_id");

-- CreateIndex
CREATE INDEX "webhooks_workspace_id_idx" ON "webhooks"("workspace_id");

-- CreateIndex
CREATE INDEX "webhooks_is_active_idx" ON "webhooks"("is_active");

-- CreateIndex
CREATE INDEX "webhook_deliveries_webhook_id_created_at_idx" ON "webhook_deliveries"("webhook_id", "created_at" DESC);

-- CreateIndex
CREATE INDEX "webhook_deliveries_success_idx" ON "webhook_deliveries"("success");

-- CreateIndex
CREATE UNIQUE INDEX "invite_codes_code_key" ON "invite_codes"("code");

-- CreateIndex
CREATE UNIQUE INDEX "invite_codes_usedById_key" ON "invite_codes"("usedById");

-- CreateIndex
CREATE INDEX "invite_codes_email_idx" ON "invite_codes"("email");

-- CreateIndex
CREATE INDEX "invite_codes_workspace_id_idx" ON "invite_codes"("workspace_id");

-- CreateIndex
CREATE INDEX "invite_codes_status_idx" ON "invite_codes"("status");

-- CreateIndex
CREATE UNIQUE INDEX "creator_profiles_user_id_key" ON "creator_profiles"("user_id");

-- CreateIndex
CREATE UNIQUE INDEX "creator_profiles_handle_key" ON "creator_profiles"("handle");

-- CreateIndex
CREATE INDEX "creator_profiles_handle_idx" ON "creator_profiles"("handle");

-- CreateIndex
CREATE INDEX "creator_profiles_tier_idx" ON "creator_profiles"("tier");

-- CreateIndex
CREATE INDEX "content_mirrors_creator_id_idx" ON "content_mirrors"("creator_id");

-- CreateIndex
CREATE INDEX "content_mirrors_mirror_status_idx" ON "content_mirrors"("mirror_status");

-- CreateIndex
CREATE INDEX "content_mirrors_created_at_idx" ON "content_mirrors"("created_at" DESC);

-- CreateIndex
CREATE UNIQUE INDEX "delivery_configs_name_key" ON "delivery_configs"("name");

-- CreateIndex
CREATE INDEX "delivery_logs_mirror_id_idx" ON "delivery_logs"("mirror_id");

-- CreateIndex
CREATE INDEX "delivery_logs_config_id_idx" ON "delivery_logs"("config_id");

-- CreateIndex
CREATE INDEX "delivery_logs_status_idx" ON "delivery_logs"("status");

-- CreateIndex
CREATE INDEX "delivery_logs_created_at_idx" ON "delivery_logs"("created_at" DESC);

-- CreateIndex
CREATE UNIQUE INDEX "creator_algorithm_profiles_creator_id_key" ON "creator_algorithm_profiles"("creator_id");

-- CreateIndex
CREATE INDEX "creator_algorithm_profiles_creator_id_idx" ON "creator_algorithm_profiles"("creator_id");

-- CreateIndex
CREATE INDEX "retention_analyses_scheduled_post_id_idx" ON "retention_analyses"("scheduled_post_id");

-- CreateIndex
CREATE INDEX "retention_analyses_creator_id_idx" ON "retention_analyses"("creator_id");

-- CreateIndex
CREATE INDEX "retention_analyses_platform_idx" ON "retention_analyses"("platform");

-- CreateIndex
CREATE INDEX "engagement_velocities_scheduled_post_id_idx" ON "engagement_velocities"("scheduled_post_id");

-- CreateIndex
CREATE INDEX "engagement_velocities_creator_id_idx" ON "engagement_velocities"("creator_id");

-- CreateIndex
CREATE INDEX "engagement_velocities_platform_idx" ON "engagement_velocities"("platform");

-- CreateIndex
CREATE INDEX "engagement_velocities_viral_probability_idx" ON "engagement_velocities"("viral_probability" DESC);

-- CreateIndex
CREATE UNIQUE INDEX "platform_ranking_factors_platform_key" ON "platform_ranking_factors"("platform");

-- CreateIndex
CREATE INDEX "platform_ranking_factors_platform_niche_idx" ON "platform_ranking_factors"("platform", "niche");

-- CreateIndex
CREATE INDEX "admin_audit_logs_admin_id_idx" ON "admin_audit_logs"("admin_id");

-- CreateIndex
CREATE INDEX "admin_audit_logs_created_at_idx" ON "admin_audit_logs"("created_at" DESC);

-- CreateIndex
CREATE INDEX "audit_logs_workspace_id_created_at_idx" ON "audit_logs"("workspace_id", "created_at" DESC);

-- CreateIndex
CREATE INDEX "audit_logs_user_id_created_at_idx" ON "audit_logs"("user_id", "created_at" DESC);

-- CreateIndex
CREATE INDEX "audit_logs_action_created_at_idx" ON "audit_logs"("action", "created_at" DESC);

-- CreateIndex
CREATE INDEX "idx_audit_action" ON "audit_logs"("action", "created_at" DESC);

-- CreateIndex
CREATE INDEX "idx_audit_user" ON "audit_logs"("user_id", "created_at" DESC);

-- CreateIndex
CREATE INDEX "idx_audit_workspace" ON "audit_logs"("workspace_id", "created_at" DESC);

-- AddForeignKey
ALTER TABLE "workspaces" ADD CONSTRAINT "workspaces_owner_id_fkey" FOREIGN KEY ("owner_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "workspace_members" ADD CONSTRAINT "workspace_members_invited_by_fkey" FOREIGN KEY ("invited_by") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "workspace_members" ADD CONSTRAINT "workspace_members_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "workspace_members" ADD CONSTRAINT "workspace_members_workspace_id_fkey" FOREIGN KEY ("workspace_id") REFERENCES "workspaces"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "social_accounts" ADD CONSTRAINT "social_accounts_workspace_id_fkey" FOREIGN KEY ("workspace_id") REFERENCES "workspaces"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "videos" ADD CONSTRAINT "videos_uploaded_by_fkey" FOREIGN KEY ("uploaded_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "videos" ADD CONSTRAINT "videos_workspace_id_fkey" FOREIGN KEY ("workspace_id") REFERENCES "workspaces"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "video_variants" ADD CONSTRAINT "video_variants_social_account_id_fkey" FOREIGN KEY ("social_account_id") REFERENCES "social_accounts"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "video_variants" ADD CONSTRAINT "video_variants_video_id_fkey" FOREIGN KEY ("video_id") REFERENCES "videos"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "hooks" ADD CONSTRAINT "hooks_video_id_fkey" FOREIGN KEY ("video_id") REFERENCES "videos"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "hooks" ADD CONSTRAINT "hooks_workspace_id_fkey" FOREIGN KEY ("workspace_id") REFERENCES "workspaces"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "scheduled_posts" ADD CONSTRAINT "scheduled_posts_ab_test_id_fkey" FOREIGN KEY ("ab_test_id") REFERENCES "ab_tests"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "scheduled_posts" ADD CONSTRAINT "scheduled_posts_social_account_id_fkey" FOREIGN KEY ("social_account_id") REFERENCES "social_accounts"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "scheduled_posts" ADD CONSTRAINT "scheduled_posts_variant_id_fkey" FOREIGN KEY ("variant_id") REFERENCES "video_variants"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "scheduled_posts" ADD CONSTRAINT "scheduled_posts_workspace_id_fkey" FOREIGN KEY ("workspace_id") REFERENCES "workspaces"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "publishing_attempts" ADD CONSTRAINT "publishing_attempts_scheduled_post_id_fkey" FOREIGN KEY ("scheduled_post_id") REFERENCES "scheduled_posts"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "publishing_attempts" ADD CONSTRAINT "publishing_attempts_workspace_id_fkey" FOREIGN KEY ("workspace_id") REFERENCES "workspaces"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ab_tests" ADD CONSTRAINT "ab_tests_workspace_id_fkey" FOREIGN KEY ("workspace_id") REFERENCES "workspaces"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "post_metrics" ADD CONSTRAINT "post_metrics_scheduled_post_id_fkey" FOREIGN KEY ("scheduled_post_id") REFERENCES "scheduled_posts"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "post_metrics" ADD CONSTRAINT "post_metrics_variant_id_fkey" FOREIGN KEY ("variant_id") REFERENCES "video_variants"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "post_metrics" ADD CONSTRAINT "post_metrics_workspace_id_fkey" FOREIGN KEY ("workspace_id") REFERENCES "workspaces"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "retention_curves" ADD CONSTRAINT "retention_curves_scheduled_post_id_fkey" FOREIGN KEY ("scheduled_post_id") REFERENCES "scheduled_posts"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "retention_curves" ADD CONSTRAINT "retention_curves_workspace_id_fkey" FOREIGN KEY ("workspace_id") REFERENCES "workspaces"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "subscriptions" ADD CONSTRAINT "subscriptions_workspace_id_fkey" FOREIGN KEY ("workspace_id") REFERENCES "workspaces"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "webhooks" ADD CONSTRAINT "webhooks_workspace_id_fkey" FOREIGN KEY ("workspace_id") REFERENCES "workspaces"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "webhook_deliveries" ADD CONSTRAINT "webhook_deliveries_webhook_id_fkey" FOREIGN KEY ("webhook_id") REFERENCES "webhooks"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "invite_codes" ADD CONSTRAINT "invite_codes_createdById_fkey" FOREIGN KEY ("createdById") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "invite_codes" ADD CONSTRAINT "invite_codes_usedById_fkey" FOREIGN KEY ("usedById") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "invite_codes" ADD CONSTRAINT "invite_codes_workspace_id_fkey" FOREIGN KEY ("workspace_id") REFERENCES "workspaces"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "creator_profiles" ADD CONSTRAINT "creator_profiles_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "content_mirrors" ADD CONSTRAINT "content_mirrors_creator_id_fkey" FOREIGN KEY ("creator_id") REFERENCES "creator_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "content_mirrors" ADD CONSTRAINT "content_mirrors_original_video_id_fkey" FOREIGN KEY ("original_video_id") REFERENCES "videos"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "delivery_logs" ADD CONSTRAINT "delivery_logs_mirror_id_fkey" FOREIGN KEY ("mirror_id") REFERENCES "content_mirrors"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "delivery_logs" ADD CONSTRAINT "delivery_logs_config_id_fkey" FOREIGN KEY ("config_id") REFERENCES "delivery_configs"("id") ON DELETE CASCADE ON UPDATE CASCADE;
