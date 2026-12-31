import { applicationDefault, initializeApp } from "firebase-admin/app";
import { Firestore, Timestamp } from "firebase-admin/firestore";

initializeApp({
  credential: applicationDefault(),
});

export const firestore = new Firestore();

// Note: This requires setting an env variable in Cloud Run
/** if (process.env.NODE_ENV !== 'production') {
  firestore.settings({
      host: "localhost:8080", // Default port for Firestore emulator
      ssl: false
  });
} */

const videoCollectionId = "videos";

export interface Video {
  id?: string;
  uid?: string;
  filename?: string;
  thumbnail?: string;
  status?: "processing" | "processed" | "failed";
  title?: string;
  description?: string;
  createdAt?: Timestamp;
}

export async function getVideo(videoId: string) {
  const snapshot = await firestore
    .collection(videoCollectionId)
    .doc(videoId)
    .get();
  return (snapshot.data() as Video) ?? {};
}

export function setVideo(videoId: string, video: Video) {
  return firestore
    .collection(videoCollectionId)
    .doc(videoId)
    .set(video, { merge: true });
}
