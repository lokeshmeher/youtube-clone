# Video hosting platform
A minimalist video hosting platform where authenticated users can upload videos.
By default all videos are converted to 360p and are public.
Shows the last 10 uploaded videos by default.

# Technologies used
**Frontend:** React, Next.js
**Backend:** Node.js deployed on Google Cloud Functions
*Database:* Google Firestore NoSQL database
*Runtime:* Docker containers
*Others:*
- Google Cloud Storage - for hosting uploaded videos.
- Google Cloud Pub/Sub - events for processing uploaded videos.
- Google Cloud Run - running Docker containers.
- Firebase Auth - signing in users using Google account.
- Firebase Functions / Google Cloud Functions - custom backend logic.

# Services
1. `yt-web-client`: React (Next.js) web app for uploading and viewing videos.
2. `video-processing-service`: Google Cloud Function that listens for Google Cloud Pub/Sub message on HTTP POST route `/process-video` and converts uploaded videos to 360p using FFMPEG library.
3. `yt-api-service`: Google Cloud Functions for:
     1. Generating signed URL (used to upload videos)
     2. Get the latest uploaded videos from Firestore database

# How to run
1. Install NodeJS, npm and Docker:
    1. https://nodejs.org/en/download
    2. https://nodejs.org/en/download/package-manager
    3. https://docs.docker.com/engine/install/
3. Create a Firebase project at https://console.firebase.google.com/ and **enable billing**. Take note of the `<PROJECT_ID>`
4. Install `gcloud` CLI by following instructions for your OS at https://cloud.google.com/sdk/docs/install and set it up.
```
gcloud auth login # Copy the output url and paste it into your browser
gcloud config set project <PROJECT_ID> # Paste your firebase / google cloud project id here.
```
5. Upload `video-processing-service` Docker image to Google Artifact Registry and deploy to Google Cloud Run.

**NOTE:** We'll be using US-central-1 location for the Google Cloud project. You can choose whichever location you prefer.

Enable artifact registry:
```
gcloud services enable artifactregistry.googleapis.com
```
(Optional) Update gcloud components:
```
gcloud components update
```
Create an Artifact registry repo:
```
gcloud artifacts repositories create video-processing-repo \
    --repository-format=docker \
    --location=us-central-1 \
    --description="Docker repository for video processing service"
```
Build the docker image. With the naming scheme docker knows where to push the image and which project.
```
docker build --platform linux/amd64 -t us-central1-docker.pkg.dev/<PROJECT_ID>/video-processing-repo/video-processing-service .
```
You may still need to configure Docker to use gcloud as the credential helper.
```
gcloud auth configure-docker us-central1-docker.pkg.dev
```
Push the Docker image to Google Artifact Registry:
```
docker push us-central1-docker.pkg.dev/<PROJECT_ID>/video-processing-repo/video-processing-service
```
Lastly, deploy to Cloud Run.
```
# Enable cloud run
gcloud services enable run.googleapis.com

# Deploy container to cloud run
gcloud run deploy video-processing-service --image us-central1-docker.pkg.dev/PROJECT_ID/video-processing-repo/video-processing-service \
  --region=us-central1 \
  --platform managed \
  --timeout=3600 \
  --memory=1Gi \
  --cpu=1 \
  --min-instances=0 \
  --max-instances=1 \
  --ingress=internal
```

6. Create a Pub/Sub topic and subscription. (Enter the deployed url of the video-processing-service from previous step in `SERVICE_URL`).
```
# Create a `video-uploads-topic` topic
gcloud pubsub topics create video-uploads-topic

# Create a subscription named `video-uploads-topic-subscription`
gcloud pubsub subscriptions create video-uploads-topic-subscription \
    --topic=video-uploads-topic \
    --push-endpoint=SERVICE_URL \
    --ack-deadline=600
```

7. Create Cloud Storage buckets.

   **NOTE**: The bucket names should be globally unique.

   We'll create 2 buckets:
   - one for raw videos (private bucket where users will upload videos to) and
   - one for processed videos (public bucket to serve processed videos from)
   We'll also configure the raw videos bucket to send file upload notification to Pub/Sub topic.
```
# Create raw videos bucket
gcloud storage buckets create gs://<BUCKET_NAME> --location=us-central1 --public-access-prevention

# Configure bucket to send file upload notifications to Pub/Sub topic
gcloud storage buckets notifications create --event-types=OBJECT_FINALIZE --topic=video-uploads-topic gs://<BUCKET_NAME>
```
Here we're using the same Pub/Sub topic name created in the previous step
```
# Create processed videos bucket
gcloud storage buckets create gs://<BUCKET_NAME> --location=us-central1 --no-public-access-prevention
```

8. Enable authentication for your Firebase project.

Navigate to https://console.firebase.google.com/ and under Build find Authentication and click get started. Then enable "Google" provider.

9. Create Firestore Database.

Navigate to https://console.firebase.google.com/ and open Firestore Database within the Build group.
Click Create Database and choose Start in production mode.

10. Deploy Firebase Functions.
```
# Install Firebase CLI.
npm install -g firebase-tools

# Authenticate with your Google account.
firebase login

# Install npm dependencies
cd yt-api-service && npm install

# Deploy firebase functions
firebase deploy --only=functions
```

11. Grant `generateUploadUrl` function access to Cloud Storage. Also, grant it permission to generate signed URLs.
```
SA_EMAIL=$(gcloud functions describe generateUploadUrl \
    --v2 \
    --region=us-central1 \
    --format="value(serviceConfig.serviceAccountEmail)")

gcloud storage buckets add-iam-policy-binding gs://<BUCKET_NAME> \
    --member="serviceAccount:${SA_EMAIL}" \
    --role="roles/storage.objectAdmin"

# Make sure IAM Service Account Credentials API is enabled.
gcloud services enable iamcredentials.googleapis.com

# Add Service Account Token Creator role to our firebase function via it's service account email
gcloud iam service-accounts add-iam-policy-binding "$SA_EMAIL" \
    --member="serviceAccount:${SA_EMAIL}" \
    --role="roles/iam.serviceAccountTokenCreator"
```

12. Enable CORS for our Cloud Storage Bucket
```
gcloud storage buckets update gs://<YOUR_RAW_VIDEOS_BUCKET_NAME> --cors-file=utils/gcs-cors.json
```

13. Assign invoker role to all users for generateUploadUrl function
```
gcloud run services add-iam-policy-binding generateUploadUrl \
    --member="allUsers" \
    --role="roles/run.invoker"
```

14. Build and deploy `yt-web-client` web app.
```
# Create docker repository on Google Artifact Registry
gcloud artifacts repositories create yt-web-client-repo \
    --repository-format=docker \
    --location=us-central1 \
    --description="Docker repository for video hosting platform web client"

# Build and push the docker image
cd yt-web-client && docker build --platform=linux/amd64 -t us-central1-docker.pkg.dev/<PROJECT_ID>/yt-web-client-repo/yt-web-client .
docker push us-central1-docker.pkg.dev/<PROJECT_ID>/yt-web-client-repo/yt-web-client

# Deploy to Cloud Run
gcloud run deploy yt-web-client --image us-central1-docker.pkg.dev/PROJECT_ID/yt-web-client-repo/yt-web-client \
    --region=us-central1 \
    --platform=managed \
    --timeout=3600 \
    --memory=1Gi \
    --cpu=1 \
    --min-instances=0 \
    --max-instances=1
```


## Future scope
There is a lot of functionality left out on purpose like thumbnails, comments, video descriptions etc. which can be easily implemented.
