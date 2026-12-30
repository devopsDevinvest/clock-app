#!/bin/bash

# Clock App - Google Cloud Run Deployment Script
# This script helps deploy the Clock App to Google Cloud Run

set -e  # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
PROJECT_ID="${GOOGLE_CLOUD_PROJECT:-your-project-id}"
SERVICE_NAME="${SERVICE_NAME:-clock-app}"
REGION="${REGION:-us-central1}"
IMAGE_NAME="gcr.io/${PROJECT_ID}/${SERVICE_NAME}"

echo -e "${GREEN}Starting deployment to Google Cloud Run${NC}"
echo "Project ID: ${PROJECT_ID}"
echo "Service Name: ${SERVICE_NAME}"
echo "Region: ${REGION}"
echo ""

# Check if gcloud is installed
if ! command -v gcloud &> /dev/null; then
    echo -e "${RED}Error: gcloud CLI is not installed${NC}"
    echo "Install from: https://cloud.google.com/sdk/docs/install"
    exit 1
fi

# Check if user is authenticated
if ! gcloud auth list --filter=status:ACTIVE --format="value(account)" | grep -q "@"; then
    echo -e "${YELLOW}Not authenticated. Running gcloud auth login...${NC}"
    gcloud auth login
fi

# Set the project
echo -e "${GREEN}Setting project to ${PROJECT_ID}${NC}"
gcloud config set project ${PROJECT_ID}

# Enable required APIs
echo -e "${GREEN}Enabling required APIs...${NC}"
gcloud services enable run.googleapis.com
gcloud services enable containerregistry.googleapis.com

# Build the container
echo -e "${GREEN}Building container image...${NC}"
docker build -f Dockerfile.cloudrun -t ${IMAGE_NAME} .

# Push to Google Container Registry
echo -e "${GREEN}Pushing image to Google Container Registry...${NC}"
docker push ${IMAGE_NAME}

# Deploy to Cloud Run
echo -e "${GREEN}Deploying to Cloud Run...${NC}"
echo -e "${YELLOW}Note: You'll need to set environment variables in the Cloud Console${NC}"
echo -e "${YELLOW}Or add --set-env-vars flags to this command${NC}"

gcloud run deploy ${SERVICE_NAME} \
  --image ${IMAGE_NAME} \
  --platform managed \
  --region ${REGION} \
  --allow-unauthenticated \
  --port 8080 \
  --memory 512Mi \
  --cpu 1 \
  --timeout 300 \
  --max-instances 10 \
  --min-instances 0

# Get the service URL
SERVICE_URL=$(gcloud run services describe ${SERVICE_NAME} --platform managed --region ${REGION} --format 'value(status.url)')

echo ""
echo -e "${GREEN}Deployment successful!${NC}"
echo -e "Service URL: ${GREEN}${SERVICE_URL}${NC}"
echo ""
echo -e "${YELLOW}Important Next Steps:${NC}"
echo "1. Set environment variables in Cloud Console:"
echo "   - FLASK_ENV=production"
echo "   - CLOCKAPP_SECRET_KEY"
echo "   - CLOCKAPP_JWT_SECRET_KEY"
echo "   - CLOCKAPP_DB_HOST"
echo "   - CLOCKAPP_DB_PORT"
echo "   - CLOCKAPP_DB_NAME"
echo "   - CLOCKAPP_DB_USER"
echo "   - CLOCKAPP_DB_PASS"
echo ""
echo "2. Test the health endpoint:"
echo "   curl ${SERVICE_URL}/health"
echo ""
echo "3. Configure your database firewall to allow Cloud Run IPs"
echo ""

# Optional: Set environment variables via command
read -p "Do you want to set environment variables now? (y/N) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    read -p "Enter CLOCKAPP_SECRET_KEY: " SECRET_KEY
    read -p "Enter CLOCKAPP_JWT_SECRET_KEY: " JWT_SECRET_KEY
    read -p "Enter CLOCKAPP_DB_HOST: " DB_HOST
    read -p "Enter CLOCKAPP_DB_PORT (default 3306): " DB_PORT
    DB_PORT=${DB_PORT:-3306}
    read -p "Enter CLOCKAPP_DB_NAME: " DB_NAME
    read -p "Enter CLOCKAPP_DB_USER: " DB_USER
    read -sp "Enter CLOCKAPP_DB_PASS: " DB_PASS
    echo
    
    echo -e "${GREEN}Updating service with environment variables...${NC}"
    gcloud run services update ${SERVICE_NAME} \
      --region ${REGION} \
      --set-env-vars="FLASK_ENV=production,CLOCKAPP_SECRET_KEY=${SECRET_KEY},CLOCKAPP_JWT_SECRET_KEY=${JWT_SECRET_KEY},CLOCKAPP_DB_HOST=${DB_HOST},CLOCKAPP_DB_PORT=${DB_PORT},CLOCKAPP_DB_NAME=${DB_NAME},CLOCKAPP_DB_USER=${DB_USER},CLOCKAPP_DB_PASS=${DB_PASS}"
    
    echo -e "${GREEN}Environment variables updated!${NC}"
fi

echo -e "${GREEN}Done!${NC}"
