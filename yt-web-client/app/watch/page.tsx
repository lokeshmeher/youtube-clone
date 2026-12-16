"use client";
import { useSearchParams } from "next/navigation";
import { Suspense } from "react";

export function WatchContent() {
  const processedBucket =
    process.env.NEXT_PUBLIC_PROCESSED_VIDEO_BUCKET_NAME ??
    "lokesh-nc-yt-processed-videos";
  const videoPrefix = `https://storage.googleapis.com/${processedBucket}/`;
  const videoSrc = useSearchParams().get("v");

  return (
    <div>
      <video controls src={videoPrefix + videoSrc} />
    </div>
  );
}

export default function Watch() {
  return (
    <Suspense fallback={<div>Loading...</div>}>
      <WatchContent />
    </Suspense>
  );
}
