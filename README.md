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

## How to Run

1. Install Node.js, npm, and Docker:
   1. [Node.js](https://nodejs.org/en/download)
   2. [npm](https://nodejs.org/en/download/package-manager)
   3. [Docker](https://docs.docker.com/engine/install/)
2. Create a Firebase project at <https://console.firebase.google.com/> and **enable
   billing**. Make note of the `<PROJECT_ID>`.
3. Install the `gcloud` CLI by following the [installation
   instructions](https://cloud.google.com/sdk/docs/install) for your operating
   system, then set up the CLI:

   ```bash
   gcloud auth login
   gcloud config set project <PROJECT_ID>
   ```

4. Upload the `video-processing-service` Docker image to Google Artifact Registry
   and deploy it to Google Cloud Run.

   **Note:** We use the `us-central1` location in the examples below. You can choose
   another location if preferred.

   Enable Artifact Registry:

   ```bash
   gcloud services enable artifactregistry.googleapis.com
   ```

   Optionally, update the `gcloud` components:

   ```bash
   gcloud components update
   ```

   Create an Artifact Registry repository:

   ```bash
   gcloud artifacts repositories create video-processing-repo \
     --repository-format=docker \
     --location=us-central1 \
     --description="Docker repository for video processing service"
   ```

   Build the Docker image. The image name identifies the registry, project, and
   repository:

   ```bash
   docker build --platform linux/amd64 \
     -t us-central1-docker.pkg.dev/<PROJECT_ID>/video-processing-repo/video-processing-service .
   ```

   If needed, configure Docker to use `gcloud` as the credential helper:

   ```bash
   gcloud auth configure-docker us-central1-docker.pkg.dev
   ```

   Push the Docker image to Google Artifact Registry:

   ```bash
   docker push us-central1-docker.pkg.dev/<PROJECT_ID>/video-processing-repo/video-processing-service
   ```

   Enable Cloud Run and deploy the container:

   ```bash
   gcloud services enable run.googleapis.com

   gcloud run deploy video-processing-service \
     --image us-central1-docker.pkg.dev/<PROJECT_ID>/video-processing-repo/video-processing-service \
     --region=us-central1 \
     --platform managed \
     --timeout=3600 \
     --memory=1Gi \
     --cpu=1 \
     --min-instances=0 \
     --max-instances=1 \
     --ingress=internal
   ```

5. Create a Pub/Sub topic and subscription. Use the deployed
   `video-processing-service` URL as `SERVICE_URL`.

   ```bash
   gcloud pubsub topics create video-uploads-topic

   gcloud pubsub subscriptions create video-uploads-topic-subscription \
     --topic=video-uploads-topic \
     --push-endpoint=<SERVICE_URL> \
     --ack-deadline=600
   ```

6. Create the Cloud Storage buckets.

   **Note:** Bucket names must be globally unique. We create two buckets: a
   private bucket for raw uploads and a public bucket for processed videos. We
   also configure the raw-video bucket to send upload notifications to Pub/Sub.

   ```bash
   gcloud storage buckets create gs://<RAW_VIDEOS_BUCKET_NAME> \
     --location=us-central1 \
     --public-access-prevention

   gcloud storage buckets notifications create \
     --event-types=OBJECT_FINALIZE \
     --topic=video-uploads-topic \
     gs://<RAW_VIDEOS_BUCKET_NAME>

   gcloud storage buckets create gs://<PROCESSED_VIDEOS_BUCKET_NAME> \
     --location=us-central1 \
     --no-public-access-prevention
   ```

   The notification uses the same Pub/Sub topic created in the previous step.

7. Enable authentication for the Firebase project:

   1. Open <https://console.firebase.google.com/>.
   2. Under **Build**, open **Authentication** and select **Get started**.
   3. Enable the **Google** sign-in provider.

8. Create a Firestore database:

   1. Open <https://console.firebase.google.com/>.
   2. Under **Build**, open **Firestore Database**.
   3. Select **Create Database** and choose **Start in production mode**.

9. Deploy the Firebase Functions:

   ```bash
   npm install -g firebase-tools
   firebase login

   cd yt-api-service
   npm install
   firebase deploy --only=functions
   ```

10. Grant the `generateUploadUrl` function access to Cloud Storage and permission
    to generate signed URLs:

    ```bash
    SA_EMAIL=$(gcloud functions describe generateUploadUrl \
      --v2 \
      --region=us-central1 \
      --format="value(serviceConfig.serviceAccountEmail)")

    gcloud storage buckets add-iam-policy-binding gs://<RAW_VIDEOS_BUCKET_NAME> \
      --member="serviceAccount:${SA_EMAIL}" \
      --role="roles/storage.objectAdmin"

    gcloud services enable iamcredentials.googleapis.com

    gcloud iam service-accounts add-iam-policy-binding "$SA_EMAIL" \
      --member="serviceAccount:${SA_EMAIL}" \
      --role="roles/iam.serviceAccountTokenCreator"
    ```

11. Enable CORS for the raw-videos Cloud Storage bucket:

    ```bash
    gcloud storage buckets update gs://<RAW_VIDEOS_BUCKET_NAME> \
      --cors-file=utils/gcs-cors.json
    ```

12. Assign the Cloud Run invoker role to all users for the `generateUploadUrl`
    function:

    ```bash
    gcloud run services add-iam-policy-binding generateUploadUrl \
      --member="allUsers" \
      --role="roles/run.invoker"
    ```

13. Build and deploy the `yt-web-client` web app:

    ```bash
    gcloud artifacts repositories create yt-web-client-repo \
      --repository-format=docker \
      --location=us-central1 \
      --description="Docker repository for video hosting platform web client"

    cd yt-web-client
    docker build --platform=linux/amd64 \
      -t us-central1-docker.pkg.dev/<PROJECT_ID>/yt-web-client-repo/yt-web-client .
    docker push us-central1-docker.pkg.dev/<PROJECT_ID>/yt-web-client-repo/yt-web-client

    gcloud run deploy yt-web-client \
      --image us-central1-docker.pkg.dev/<PROJECT_ID>/yt-web-client-repo/yt-web-client \
      --region=us-central1 \
      --platform=managed \
      --timeout=3600 \
      --memory=1Gi \
      --cpu=1 \
      --min-instances=0 \
      --max-instances=1
    ```

## Future Scope

Potential future functionality includes thumbnails, comments, video descriptions,
and other features that are currently omitted.
