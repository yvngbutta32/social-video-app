import {
  CreateBucketCommand,
  HeadBucketCommand,
  S3Client,
} from '@aws-sdk/client-s3';

const endpoint = process.env.MINIO_ENDPOINT || 'localhost';
const port = process.env.MINIO_PORT || '9000';
const bucket = process.env.MINIO_BUCKET || 'videos';
const client = new S3Client({
  endpoint: `${process.env.MINIO_USE_SSL === 'true' ? 'https' : 'http'}://${endpoint}:${port}`,
  region: 'us-east-1',
  credentials: {
    accessKeyId: process.env.MINIO_ACCESS_KEY,
    secretAccessKey: process.env.MINIO_SECRET_KEY,
  },
  forcePathStyle: true,
});

try {
  await client.send(new HeadBucketCommand({ Bucket: bucket }));
  console.log(`MinIO bucket is ready: ${bucket}`);
} catch (error) {
  try {
    await client.send(new CreateBucketCommand({ Bucket: bucket }));
    console.log(`Created MinIO bucket: ${bucket}`);
  } catch (createError) {
    const code = createError?.name || createError?.Code || 'unknown';
    if (code === 'BucketAlreadyOwnedByYou' || code === 'BucketAlreadyExists') {
      console.log(`MinIO bucket is ready: ${bucket}`);
    } else {
      console.error(`Unable to create MinIO bucket (${code})`);
      process.exitCode = 1;
    }
  }
}
