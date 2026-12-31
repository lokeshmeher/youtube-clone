#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SETTINGS_FILE="$ROOT_DIR/.deploy.env"

prompt_required() {
  local prompt="$1"
  local default_value="${2:-}"
  local value
  while true; do
    if [[ -n "$default_value" ]]; then
      read -r -p "$prompt [$default_value]: " value
      value="${value:-$default_value}"
    else
      read -r -p "$prompt: " value
    fi
    if [[ -n "$value" ]]; then
      printf '%s' "$value"
      return
    fi
    printf 'A value is required.\n' >&2
  done
}

SAVED_PROJECT_ID=""
SAVED_LOCATION=""
SAVED_RAW_BUCKET_NAME=""
SAVED_PROCESSED_BUCKET_NAME=""
SAVED_THUMBNAILS_BUCKET_NAME=""
SAVED_FIREBASE_API_KEY=""
SAVED_FIREBASE_AUTH_DOMAIN=""
SAVED_FIREBASE_APP_ID=""

if [[ -f "$SETTINGS_FILE" ]]; then
  while IFS='=' read -r key value || [[ -n "${key:-}" ]]; do
    case "$key" in
      PROJECT_ID) SAVED_PROJECT_ID="$value" ;;
      LOCATION) SAVED_LOCATION="$value" ;;
      RAW_BUCKET_NAME) SAVED_RAW_BUCKET_NAME="$value" ;;
      PROCESSED_BUCKET_NAME) SAVED_PROCESSED_BUCKET_NAME="$value" ;;
      THUMBNAILS_BUCKET_NAME) SAVED_THUMBNAILS_BUCKET_NAME="$value" ;;
      FIREBASE_API_KEY) SAVED_FIREBASE_API_KEY="$value" ;;
      FIREBASE_AUTH_DOMAIN) SAVED_FIREBASE_AUTH_DOMAIN="$value" ;;
      FIREBASE_APP_ID) SAVED_FIREBASE_APP_ID="$value" ;;
    esac
  done < "$SETTINGS_FILE"
fi

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    printf 'Required command not found: %s\n' "$1" >&2
    exit 1
  fi
}

ensure_repository() {
  local name="$1"
  local description="$2"
  if ! gcloud artifacts repositories describe "$name" \
    --location="$LOCATION" >/dev/null 2>&1; then
    gcloud artifacts repositories create "$name" \
      --repository-format=docker \
      --location="$LOCATION" \
      --description="$description"
  fi
}

ensure_topic() {
  if ! gcloud pubsub topics describe video-uploads-topic >/dev/null 2>&1; then
    gcloud pubsub topics create video-uploads-topic
  fi
}

ensure_bucket() {
  local name="$1"
  local access_prevention="$2"
  if ! gcloud storage buckets describe "gs://${name}" >/dev/null 2>&1; then
    gcloud storage buckets create "gs://${name}" \
      --location="$LOCATION" \
      "$access_prevention"
  fi
}

for command_name in gcloud docker npm firebase; do
  require_command "$command_name"
done

PROJECT_ID="$(prompt_required 'Google Cloud / Firebase project ID' "$SAVED_PROJECT_ID")"
LOCATION="$(prompt_required 'Google Cloud location (for example us-central1)' "$SAVED_LOCATION")"
RAW_BUCKET_NAME="$(prompt_required 'Globally unique raw videos bucket name' "$SAVED_RAW_BUCKET_NAME")"
PROCESSED_BUCKET_NAME="$(prompt_required 'Globally unique processed videos bucket name' "$SAVED_PROCESSED_BUCKET_NAME")"
THUMBNAILS_BUCKET_NAME="$(prompt_required 'Globally unique thumbnails bucket name' "$SAVED_THUMBNAILS_BUCKET_NAME")"
FIREBASE_API_KEY="$(prompt_required 'Firebase Web API key' "$SAVED_FIREBASE_API_KEY")"
FIREBASE_AUTH_DOMAIN="$(prompt_required 'Firebase Auth domain (for example my-project.firebaseapp.com)' "$SAVED_FIREBASE_AUTH_DOMAIN")"
FIREBASE_APP_ID="$(prompt_required 'Firebase Web app ID' "$SAVED_FIREBASE_APP_ID")"

if [[ ! "$RAW_BUCKET_NAME" =~ ^[a-z0-9][a-z0-9._-]{1,61}[a-z0-9]$ ]]; then
  printf 'Invalid raw bucket name: use 3-63 lowercase letters, numbers, dots, underscores, or hyphens; start and end with a letter or number.\n' >&2
  exit 1
fi
if [[ ! "$PROCESSED_BUCKET_NAME" =~ ^[a-z0-9][a-z0-9._-]{1,61}[a-z0-9]$ ]]; then
  printf 'Invalid processed bucket name: use 3-63 lowercase letters, numbers, dots, underscores, or hyphens; start and end with a letter or number.\n' >&2
  exit 1
fi
if [[ ! "$THUMBNAILS_BUCKET_NAME" =~ ^[a-z0-9][a-z0-9._-]{1,61}[a-z0-9]$ ]]; then
  printf 'Invalid thumbnails bucket name: use 3-63 lowercase letters, numbers, dots, underscores, or hyphens; start and end with a letter or number.\n' >&2
  exit 1
fi
if [[ "$RAW_BUCKET_NAME" == "$PROCESSED_BUCKET_NAME" \
  || "$RAW_BUCKET_NAME" == "$THUMBNAILS_BUCKET_NAME" \
  || "$PROCESSED_BUCKET_NAME" == "$THUMBNAILS_BUCKET_NAME" ]]; then
  printf 'Raw, processed, and thumbnails bucket names must be different.\n' >&2
  exit 1
fi

umask 077
cat > "$SETTINGS_FILE" <<EOF
PROJECT_ID=${PROJECT_ID}
LOCATION=${LOCATION}
RAW_BUCKET_NAME=${RAW_BUCKET_NAME}
PROCESSED_BUCKET_NAME=${PROCESSED_BUCKET_NAME}
THUMBNAILS_BUCKET_NAME=${THUMBNAILS_BUCKET_NAME}
FIREBASE_API_KEY=${FIREBASE_API_KEY}
FIREBASE_AUTH_DOMAIN=${FIREBASE_AUTH_DOMAIN}
FIREBASE_APP_ID=${FIREBASE_APP_ID}
EOF
chmod 600 "$SETTINGS_FILE"
printf 'Saved deployment settings to %s\n' "$SETTINGS_FILE"

cat > "$ROOT_DIR/yt-web-client/.env.local" <<EOF
NEXT_PUBLIC_FIREBASE_API_KEY=${FIREBASE_API_KEY}
NEXT_PUBLIC_FIREBASE_AUTH_DOMAIN=${FIREBASE_AUTH_DOMAIN}
NEXT_PUBLIC_FIREBASE_PROJECT_ID=${PROJECT_ID}
NEXT_PUBLIC_FIREBASE_APP_ID=${FIREBASE_APP_ID}
NEXT_PUBLIC_PROCESSED_VIDEO_BUCKET_NAME=${PROCESSED_BUCKET_NAME}
NEXT_PUBLIC_THUMBNAILS_BUCKET_NAME=${THUMBNAILS_BUCKET_NAME}
EOF
chmod 600 "$ROOT_DIR/yt-web-client/.env.local"
printf 'Created %s for local Next.js development\n' "$ROOT_DIR/yt-web-client/.env.local"

printf '\nThe Firebase project must have billing enabled.\n'
printf 'Before continuing, create a Firebase Web app in the Firebase console and enable Google sign-in and Firestore in production mode.\n'
read -r -p 'Have you completed those Firebase console steps? [y/N] ' confirmation
if [[ ! "$confirmation" =~ ^[Yy]$ ]]; then
  printf 'Complete the Firebase console setup, then run this script again.\n' >&2
  exit 1
fi

gcloud config set project "$PROJECT_ID"
gcloud services enable artifactregistry.googleapis.com run.googleapis.com \
  pubsub.googleapis.com storage.googleapis.com cloudfunctions.googleapis.com \
  cloudbuild.googleapis.com
gcloud auth configure-docker "${LOCATION}-docker.pkg.dev" --quiet

PROCESSING_IMAGE="${LOCATION}-docker.pkg.dev/${PROJECT_ID}/video-processing-repo/video-processing-service"
WEB_IMAGE="${LOCATION}-docker.pkg.dev/${PROJECT_ID}/yt-web-client-repo/yt-web-client"

ensure_repository video-processing-repo \
  "Docker repository for video processing service"
docker build --platform linux/amd64 -t "$PROCESSING_IMAGE" \
  "$ROOT_DIR/video-processing-service"
docker push "$PROCESSING_IMAGE"

gcloud run deploy video-processing-service \
  --image="$PROCESSING_IMAGE" \
  --region="$LOCATION" \
  --platform=managed \
  --timeout=3600 \
  --memory=1Gi \
  --cpu=1 \
  --min-instances=0 \
  --max-instances=1 \
  --ingress=internal \
  --set-env-vars="RAW_VIDEO_BUCKET_NAME=${RAW_BUCKET_NAME},PROCESSED_VIDEO_BUCKET_NAME=${PROCESSED_BUCKET_NAME},THUMBNAIL_BUCKET_NAME=${THUMBNAILS_BUCKET_NAME}"

SERVICE_URL="$(gcloud run services describe video-processing-service \
  --region="$LOCATION" \
  --format='value(status.url)')"
if [[ -z "$SERVICE_URL" ]]; then
  printf 'Could not determine the deployed video-processing-service URL.\n' >&2
  exit 1
fi

ensure_topic
if ! gcloud pubsub subscriptions describe video-uploads-topic-subscription \
  >/dev/null 2>&1; then
  gcloud pubsub subscriptions create video-uploads-topic-subscription \
    --topic=video-uploads-topic \
    --push-endpoint="${SERVICE_URL}/process-video" \
    --ack-deadline=600 \
    --min-retry-delay=10s
fi

ensure_bucket "$RAW_BUCKET_NAME" --public-access-prevention
if ! gcloud storage buckets notifications list "gs://${RAW_BUCKET_NAME}" \
  | grep -Fq 'video-uploads-topic'; then
  # Allow the Cloud Storage service agent time to become available.
  sleep 30
  gcloud storage buckets notifications create \
    --event-types=OBJECT_FINALIZE \
    --topic=video-uploads-topic \
    "gs://${RAW_BUCKET_NAME}"
fi
ensure_bucket "$PROCESSED_BUCKET_NAME" --no-public-access-prevention
ensure_bucket "$THUMBNAILS_BUCKET_NAME" --no-public-access-prevention

FUNCTIONS_ENV_FILE="$ROOT_DIR/yt-api-service/functions/.env.${PROJECT_ID}"
cat > "$FUNCTIONS_ENV_FILE" <<EOF
RAW_VIDEO_BUCKET_NAME=${RAW_BUCKET_NAME}
FUNCTIONS_REGION=${LOCATION}
EOF

(
  cd "$ROOT_DIR/yt-api-service"
  npm --prefix functions install
  firebase deploy --only=functions,firestore:indexes --project="$PROJECT_ID"
)

SA_EMAIL="$(gcloud functions describe generateUploadUrl \
  --v2 \
  --region="$LOCATION" \
  --project="$PROJECT_ID" \
  --format='value(serviceConfig.serviceAccountEmail)')"
if [[ -z "$SA_EMAIL" ]]; then
  printf 'Could not determine the generateUploadUrl service account.\n' >&2
  exit 1
fi

gcloud storage buckets add-iam-policy-binding "gs://${RAW_BUCKET_NAME}" \
  --member="serviceAccount:${SA_EMAIL}" \
  --role="roles/storage.objectAdmin"
gcloud services enable iamcredentials.googleapis.com
gcloud iam service-accounts add-iam-policy-binding "$SA_EMAIL" \
  --member="serviceAccount:${SA_EMAIL}" \
  --role="roles/iam.serviceAccountTokenCreator"
gcloud storage buckets update "gs://${RAW_BUCKET_NAME}" \
  --cors-file="$ROOT_DIR/utils/gcs-cors.json"
RUN_SERVICE_RESOURCE="$(gcloud functions describe generateUploadUrl \
  --v2 \
  --region="$LOCATION" \
  --project="$PROJECT_ID" \
  --format='value(serviceConfig.service)')"
if [[ -z "$RUN_SERVICE_RESOURCE" ]]; then
  printf 'Could not determine the Cloud Run service for generateUploadUrl.\n' >&2
  exit 1
fi
RUN_SERVICE_NAME="${RUN_SERVICE_RESOURCE##*/}"
gcloud run services add-iam-policy-binding "$RUN_SERVICE_NAME" \
  --region="$LOCATION" \
  --project="$PROJECT_ID" \
  --member=allUsers \
  --role=roles/run.invoker

ensure_repository yt-web-client-repo \
  "Docker repository for video hosting platform web client"
docker build --platform linux/amd64 \
  --build-arg "NEXT_PUBLIC_FIREBASE_API_KEY=${FIREBASE_API_KEY}" \
  --build-arg "NEXT_PUBLIC_FIREBASE_AUTH_DOMAIN=${FIREBASE_AUTH_DOMAIN}" \
  --build-arg "NEXT_PUBLIC_FIREBASE_PROJECT_ID=${PROJECT_ID}" \
  --build-arg "NEXT_PUBLIC_FIREBASE_APP_ID=${FIREBASE_APP_ID}" \
  --build-arg "NEXT_PUBLIC_PROCESSED_VIDEO_BUCKET_NAME=${PROCESSED_BUCKET_NAME}" \
  --build-arg "NEXT_PUBLIC_THUMBNAILS_BUCKET_NAME=${THUMBNAILS_BUCKET_NAME}" \
  -t "$WEB_IMAGE" "$ROOT_DIR/yt-web-client"
docker push "$WEB_IMAGE"
gcloud run deploy yt-web-client \
  --image="$WEB_IMAGE" \
  --region="$LOCATION" \
  --platform=managed \
  --timeout=3600 \
  --memory=1Gi \
  --cpu=1 \
  --min-instances=0 \
  --max-instances=1

printf '\nDeployment complete.\n'
WEB_URL="$(gcloud run services describe yt-web-client \
  --region="$LOCATION" \
  --project="$PROJECT_ID" \
  --format='value(status.url)')"
if [[ -z "$WEB_URL" ]]; then
  printf 'Could not determine the deployed yt-web-client URL.\n' >&2
  exit 1
fi

FIREBASE_AUTH_SETTINGS_URL="https://console.firebase.google.com/project/${PROJECT_ID}/authentication/settings"
WEB_DOMAIN="${WEB_URL#https://}"
WEB_DOMAIN="${WEB_DOMAIN#http://}"
WEB_DOMAIN="${WEB_DOMAIN%%/*}"

printf 'yt-web-client URL: %s\n' "$WEB_URL"
printf '\nOpen this Firebase Authentication settings page in your browser:\n%s\n' \
  "$FIREBASE_AUTH_SETTINGS_URL"
if command -v open >/dev/null 2>&1; then
  if ! open "$FIREBASE_AUTH_SETTINGS_URL"; then
    printf 'Could not open a browser automatically; copy the Firebase URL above into your browser.\n'
  fi
elif command -v xdg-open >/dev/null 2>&1; then
  xdg-open "$FIREBASE_AUTH_SETTINGS_URL" >/dev/null 2>&1 &
else
  printf 'Could not open a browser automatically; copy the Firebase URL above into your browser.\n'
fi
printf '\nUnder Authorized domains, add this domain and click "Add domain":\n%s\n' \
  "$WEB_DOMAIN"
printf 'Use the domain only (without https:// or a path).\n'
read -r -p 'Press Enter after you have added the domain in Firebase Authentication settings. '

printf '\nOpening the deployed web app: %s\n' "$WEB_URL"
if command -v open >/dev/null 2>&1; then
  if ! open "$WEB_URL"; then
    printf 'Could not open a browser automatically; copy the web app URL above into your browser.\n'
  fi
elif command -v xdg-open >/dev/null 2>&1; then
  xdg-open "$WEB_URL" >/dev/null 2>&1 &
else
  printf 'Could not open a browser automatically; copy the web app URL above into your browser.\n'
fi
