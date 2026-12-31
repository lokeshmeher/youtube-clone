import { httpsCallable } from "firebase/functions";
import type { Timestamp } from "firebase/firestore";
import { functions } from "./index";

const generateUploadUrlFunction = httpsCallable(functions, "generateUploadUrl");
const getVideosFunction = httpsCallable(functions, "getVideos");

export async function uploadVideo(file: File) {
  const response: any = await generateUploadUrlFunction({
    fileExtension: file.name.split(".").pop(),
  });

  const uploadResult = await fetch(response?.data?.url, {
    method: "PUT",
    body: file,
    headers: {
      "Content-Type": file.type,
    },
  });

  return uploadResult;
}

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

export async function getVideos() {
  const response: any = await getVideosFunction();
  return response?.data as Video[];
}
