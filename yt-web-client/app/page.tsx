import { getVideos } from "@/lib/firebase/functions";
import { Suspense } from "react";
import Link from "next/link";
import Image from "next/image";
import styles from "./page.module.css";

async function VideoList() {
  const videos = await getVideos();

  return (
    <>
      {videos.map((video) => (
        <Link key={video.filename} href={`/watch?v=${video.filename}`}>
          <Image
            src={"/thumbnail.png"}
            alt="video"
            width={120}
            height={80}
            className={styles.thumbnail}
          />
        </Link>
      ))}
    </>
  );
}

export default function Home() {
  return (
    <main>
      <Suspense fallback={<p>Loading videos...</p>}>
        <VideoList />
      </Suspense>
    </main>
  );
}

export const instant = false;
