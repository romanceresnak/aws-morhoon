#!/bin/bash

# ============================================================================
# MOORHUHN-AS-A-SERVICE - ONE-COMMAND DEPLOYMENT
# ============================================================================
# Tento skript urobí VŠETKO za teba:
# ✅ Skontroluje prerequisites
# ✅ Nainštaluje všetky dependencies
# ✅ Bootstrap-ne AWS CDK
# ✅ Deploy-ne infraštruktúru
# ✅ Build-ne frontend
# ✅ Upload-ne na AWS
# ✅ Spustí hru
# ============================================================================

set -e  # Exit on error

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Emojis
ROCKET="🚀"
CHECK="✅"
CROSS="❌"
WARN="⚠️"
INFO="ℹ️"
FIRE="🔥"
CHICKEN="🦃"

# Banner
echo ""
echo -e "${MAGENTA}╔════════════════════════════════════════════════════════════╗${NC}"
echo -e "${MAGENTA}║                                                            ║${NC}"
echo -e "${MAGENTA}║          ${CHICKEN}  MOORHUHN-AS-A-SERVICE ${CHICKEN}                  ║${NC}"
echo -e "${MAGENTA}║                                                            ║${NC}"
echo -e "${MAGENTA}║          One-Command AWS Serverless Deployment            ║${NC}"
echo -e "${MAGENTA}║                                                            ║${NC}"
echo -e "${MAGENTA}╚════════════════════════════════════════════════════════════╝${NC}"
echo ""

# ============================================================================
# STEP 1: Prerequisites Check
# ============================================================================
echo -e "${CYAN}${INFO} Checking prerequisites...${NC}"
echo ""

# Check Node.js
if ! command -v node &> /dev/null; then
    echo -e "${RED}${CROSS} Node.js is not installed${NC}"
    echo -e "${YELLOW}   Please install Node.js 20.x or later from https://nodejs.org${NC}"
    exit 1
fi

NODE_VERSION=$(node -v | cut -d'v' -f2 | cut -d'.' -f1)
if [ "$NODE_VERSION" -lt 18 ]; then
    echo -e "${RED}${CROSS} Node.js version is too old (need 18+)${NC}"
    echo -e "${YELLOW}   Current version: $(node -v)${NC}"
    exit 1
fi
echo -e "${GREEN}${CHECK} Node.js $(node -v)${NC}"

# Check npm
if ! command -v npm &> /dev/null; then
    echo -e "${RED}${CROSS} npm is not installed${NC}"
    exit 1
fi
echo -e "${GREEN}${CHECK} npm $(npm -v)${NC}"

# Check AWS CLI
if ! command -v aws &> /dev/null; then
    echo -e "${RED}${CROSS} AWS CLI is not installed${NC}"
    echo -e "${YELLOW}   Please install from: https://aws.amazon.com/cli/${NC}"
    exit 1
fi
echo -e "${GREEN}${CHECK} AWS CLI $(aws --version | cut -d' ' -f1 | cut -d'/' -f2)${NC}"

# Check AWS credentials
if ! aws sts get-caller-identity &> /dev/null; then
    echo -e "${RED}${CROSS} AWS credentials not configured${NC}"
    echo -e "${YELLOW}   Run: aws configure${NC}"
    exit 1
fi

AWS_ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
AWS_REGION=${AWS_REGION:-$(aws configure get region)}
AWS_REGION=${AWS_REGION:-eu-central-1}

echo -e "${GREEN}${CHECK} AWS Account: ${AWS_ACCOUNT}${NC}"
echo -e "${GREEN}${CHECK} AWS Region: ${AWS_REGION}${NC}"

echo ""
echo -e "${GREEN}${FIRE} All prerequisites met!${NC}"
echo ""

# Confirm deployment
echo -e "${YELLOW}${WARN} This will deploy infrastructure to AWS account: ${AWS_ACCOUNT}${NC}"
echo -e "${YELLOW}   Estimated cost: ~$0.10 for testing (Free Tier)${NC}"
echo ""
read -p "$(echo -e ${CYAN}Continue with deployment? [y/N]: ${NC})" -n 1 -r
echo ""
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo -e "${YELLOW}Deployment cancelled.${NC}"
    exit 0
fi

echo ""

# ============================================================================
# STEP 2: Install Dependencies
# ============================================================================
echo -e "${CYAN}${ROCKET} Step 1/5: Installing dependencies...${NC}"
echo ""

# Backend dependencies
echo "  Installing backend/submit_score..."
cd backend/submit_score
npm install --prefer-offline --no-audit --loglevel=error 2>&1 | grep -v "^npm WARN" || true
cd ../..

echo "  Installing backend/get_leaderboard..."
cd backend/get_leaderboard
npm install --prefer-offline --no-audit --loglevel=error 2>&1 | grep -v "^npm WARN" || true
cd ../..

# Infrastructure dependencies
echo "  Installing infrastructure (CDK)..."
cd infra
npm install --prefer-offline --no-audit --loglevel=error 2>&1 | grep -v "^npm WARN" || true
cd ..

# Frontend dependencies
echo "  Installing frontend..."
cd frontend
npm install --prefer-offline --no-audit --loglevel=error 2>&1 | grep -v "^npm WARN" || true
cd ..

echo -e "${GREEN}${CHECK} All dependencies installed${NC}"
echo ""

# ============================================================================
# STEP 3: Bootstrap & Deploy CDK
# ============================================================================
echo -e "${CYAN}${ROCKET} Step 2/5: Deploying AWS infrastructure...${NC}"
echo ""

cd infra

# Bootstrap CDK
echo "  Bootstrapping AWS CDK..."
npx cdk bootstrap aws://$AWS_ACCOUNT/$AWS_REGION --require-approval never > /dev/null 2>&1

# Deploy infrastructure
echo "  Deploying CloudFormation stack..."
echo -e "${YELLOW}  (This may take 3-5 minutes...)${NC}"
npx cdk deploy --require-approval never --outputs-file ../outputs.json

cd ..

echo -e "${GREEN}${CHECK} Infrastructure deployed${NC}"
echo ""

# ============================================================================
# STEP 4: Extract Outputs
# ============================================================================
echo -e "${CYAN}${ROCKET} Step 3/5: Configuring application...${NC}"
echo ""

# Parse outputs from CloudFormation
if [ -f "outputs.json" ]; then
    API_URL=$(cat outputs.json | grep -o '"ApiEndpoint"[^,]*' | cut -d'"' -f4)
    S3_BUCKET=$(cat outputs.json | grep -o '"S3BucketName"[^,]*' | cut -d'"' -f4)
    WEBSITE_URL=$(cat outputs.json | grep -o '"WebsiteURL"[^,]*' | cut -d'"' -f4)
    DISTRIBUTION_ID=$(cat outputs.json | grep -o '"DistributionId"[^,]*' | cut -d'"' -f4)
else
    # Fallback: query CloudFormation directly
    API_URL=$(aws cloudformation describe-stacks \
        --stack-name MoorhuhnStack \
        --query 'Stacks[0].Outputs[?OutputKey==`ApiEndpoint`].OutputValue' \
        --output text)

    S3_BUCKET=$(aws cloudformation describe-stacks \
        --stack-name MoorhuhnStack \
        --query 'Stacks[0].Outputs[?OutputKey==`S3BucketName`].OutputValue' \
        --output text)

    WEBSITE_URL=$(aws cloudformation describe-stacks \
        --stack-name MoorhuhnStack \
        --query 'Stacks[0].Outputs[?OutputKey==`WebsiteURL`].OutputValue' \
        --output text)

    DISTRIBUTION_ID=$(aws cloudformation describe-stacks \
        --stack-name MoorhuhnStack \
        --query 'Stacks[0].Outputs[?OutputKey==`DistributionId`].OutputValue' \
        --output text)
fi

echo "  API Endpoint: $API_URL"
echo "  S3 Bucket: $S3_BUCKET"
echo "  CloudFront URL: $WEBSITE_URL"

echo -e "${GREEN}${CHECK} Configuration extracted${NC}"
echo ""

# ============================================================================
# STEP 5: Build Frontend
# ============================================================================
echo -e "${CYAN}${ROCKET} Step 4/5: Building frontend...${NC}"
echo ""

cd frontend

# Create .env with API URL
echo "REACT_APP_API_URL=$API_URL" > .env

# Build
echo "  Compiling React application..."
npm run build > /dev/null 2>&1

echo -e "${GREEN}${CHECK} Frontend built${NC}"
echo ""

# ============================================================================
# STEP 6: Deploy to S3 + CloudFront
# ============================================================================
echo -e "${CYAN}${ROCKET} Step 5/5: Uploading to AWS...${NC}"
echo ""

echo "  Syncing to S3 bucket..."
aws s3 sync build/ s3://$S3_BUCKET/ \
    --delete \
    --cache-control "max-age=31536000,public" \
    --exclude index.html \
    > /dev/null 2>&1

aws s3 cp build/index.html s3://$S3_BUCKET/index.html \
    --cache-control "max-age=0,no-cache,no-store,must-revalidate" \
    > /dev/null 2>&1

echo "  Invalidating CloudFront cache..."
aws cloudfront create-invalidation \
    --distribution-id $DISTRIBUTION_ID \
    --paths "/*" \
    > /dev/null 2>&1

cd ..

echo -e "${GREEN}${CHECK} Deployment complete${NC}"
echo ""

# ============================================================================
# SUCCESS BANNER
# ============================================================================
echo ""
echo -e "${GREEN}╔════════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║                                                            ║${NC}"
echo -e "${GREEN}║              ${FIRE}  DEPLOYMENT SUCCESSFUL! ${FIRE}                ║${NC}"
echo -e "${GREEN}║                                                            ║${NC}"
echo -e "${GREEN}╚════════════════════════════════════════════════════════════╝${NC}"
echo ""

# ============================================================================
# FINAL OUTPUT
# ============================================================================
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${GREEN}${CHICKEN} Your game is live at:${NC}"
echo ""
echo -e "   ${BLUE}${WEBSITE_URL}${NC}"
echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${YELLOW}Quick commands:${NC}"
echo ""
echo -e "  ${GREEN}${INFO} View Lambda logs:${NC}"
echo "    aws logs tail /aws/lambda/moorhuhn-submit-score --follow"
echo ""
echo -e "  ${GREEN}${INFO} Check DynamoDB scores:${NC}"
echo "    aws dynamodb scan --table-name MoorhuhnScores --limit 10"
echo ""
echo -e "  ${GREEN}${INFO} Open game in browser:${NC}"
echo "    open $WEBSITE_URL"
echo ""
echo -e "  ${GREEN}${INFO} Destroy everything:${NC}"
echo "    cd infra && npm run destroy"
echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${MAGENTA}Happy hunting! ${CHICKEN}${NC}"
echo ""

# Save URLs to file
cat > DEPLOYED_URLS.txt << EOF
Moorhuhn-as-a-Service - Deployment Info
========================================

Deployed: $(date)
AWS Account: $AWS_ACCOUNT
AWS Region: $AWS_REGION

URLs:
-----
Game: $WEBSITE_URL
API: $API_URL

AWS Resources:
--------------
S3 Bucket: $S3_BUCKET
CloudFront Distribution: $DISTRIBUTION_ID
DynamoDB Table: MoorhuhnScores

Monitoring:
-----------
Lambda Logs:
  aws logs tail /aws/lambda/moorhuhn-submit-score --follow
  aws logs tail /aws/lambda/moorhuhn-get-leaderboard --follow

DynamoDB Scan:
  aws dynamodb scan --table-name MoorhuhnScores

CloudWatch Dashboard:
  https://console.aws.amazon.com/cloudwatch/home?region=$AWS_REGION

Cleanup:
--------
To destroy all resources:
  cd infra && npm run destroy
EOF

echo -e "${GREEN}${INFO} Deployment info saved to DEPLOYED_URLS.txt${NC}"
echo ""

# Auto-open browser (optional)
if command -v open &> /dev/null; then
    read -p "$(echo -e ${CYAN}Open game in browser now? [Y/n]: ${NC})" -n 1 -r
    echo ""
    if [[ ! $REPLY =~ ^[Nn]$ ]]; then
        open "$WEBSITE_URL"
    fi
elif command -v xdg-open &> /dev/null; then
    read -p "$(echo -e ${CYAN}Open game in browser now? [Y/n]: ${NC})" -n 1 -r
    echo ""
    if [[ ! $REPLY =~ ^[Nn]$ ]]; then
        xdg-open "$WEBSITE_URL"
    fi
fi

echo -e "${GREEN}Done! ${CHICKEN}${NC}"
