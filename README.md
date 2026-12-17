# Video Hosting Platform

A minimalist video hosting platform where authenticated users can upload videos.
By default, all videos are converted to 360p and are public. The platform shows the
last 10 uploaded videos by default.

## Technologies Used

**Frontend:** React, Next.js

**Backend:** Node.js deployed on Google Cloud Functions

**Database:** Google Firestore NoSQL database

**Runtime:** Docker containers

**Other services:**

- Google Cloud Storage for hosting uploaded videos.
- Google Cloud Pub/Sub for processing uploaded-video events.
- Google Cloud Run for running Docker containers.
- Firebase Authentication for signing in users with a Google account.
- Firebase Functions / Google Cloud Functions for custom backend logic.

## Services

1. `yt-web-client`: A React (Next.js) web app for uploading and viewing videos.
2. `video-processing-service`: A Google Cloud Run service that listens for Google
   Cloud Pub/Sub messages on the HTTP POST route `/process-video` and converts
   uploaded videos to 360p using FFmpeg.
3. `yt-api-service`: Google Cloud Functions that:
   1. Generate signed URLs for uploading videos.
   2. Get the latest uploaded videos from the Firestore database.

## Deployment

1. Install [Node.js/npm](https://nodejs.org/en/download), [Docker](https://docs.docker.com/engine/install/),
   the [Google Cloud CLI](https://cloud.google.com/sdk/docs/install), and
   [Firebase CLI](https://firebase.google.com/docs/cli). Authenticate with
   `gcloud auth login` and `firebase login`.
2. Create a Firebase project at <https://console.firebase.google.com/> and enable
   billing. Register a Firebase Web app (take note of the project config which will be later required when deploying), enable Google sign-in under
   **Authentication**, and create a Firestore database in production mode.
3. From the repository root, run:

   ```bash
   ./deploy.sh
   ```

   The script prompts for the project ID, Cloud location, globally unique raw
   and processed bucket names, and Firebase Web app configuration (API key,
   Auth domain, and App ID). It builds and deploys the services, configures
   storage, Pub/Sub, and function permissions, then prints the web app URL.
   Existing Artifact Registry repositories, Pub/Sub topics/subscriptions, and
   storage buckets are reused when present. Prompted values are saved in the
   ignored `.deploy.env` file; on later runs, press Enter to reuse each shown
   value or type a replacement. Delete that file to start with blank prompts.
   At the end, the script opens the Firebase Authentication settings page and
   asks you to add the deployed web app's domain under **Authorized domains**.
   Enter the hostname only (without `https://` or a path), then click **Add
   domain** and press Enter in the terminal. The script then opens the deployed
   web app in your browser.

### Local Next.js development

The deployment script creates `yt-web-client/.env.local` with the prompted
Firebase and processed-bucket values. That file is ignored by Git and used
automatically by Next.js.

For a manual local setup, copy
[`yt-web-client/.env.example`](/Users/lokeshmeher/Code/neetcode%20fullstack%20tutorial/youtube-clone/yt-web-client/.env.example)
to `yt-web-client/.env.local`, fill in the values, and run:

```bash
cd yt-web-client
npm install
npm run dev
```

## Future Scope

Potential future functionality includes thumbnails, comments, video descriptions,
and other features that are currently omitted.
