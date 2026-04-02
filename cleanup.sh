#!/bin/bash

# ============================================================================
# MOORHUHN CLEANUP SCRIPT
# ============================================================================
# Tento skript odstráni všetky AWS zdroje
# ============================================================================

# Colors
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
NC='\033[0m'

echo ""
echo -e "${YELLOW}⚠️  WARNING: This will DELETE all AWS resources!${NC}"
echo ""
echo "   Resources to be deleted:"
echo "   - DynamoDB table (MoorhuhnScores)"
echo "   - Lambda functions (submit_score, get_leaderboard)"
echo "   - API Gateway (MoorhuhnAPI)"
echo "   - S3 bucket (all game files)"
echo "   - CloudFront distribution"
echo "   - SNS topic"
echo ""
echo -e "${RED}   ALL DATA WILL BE LOST!${NC}"
echo ""

read -p "$(echo -e ${YELLOW}Are you sure? Type 'DELETE' to confirm: ${NC})" CONFIRM

if [ "$CONFIRM" != "DELETE" ]; then
    echo -e "${GREEN}Cleanup cancelled.${NC}"
    exit 0
fi

echo ""
echo -e "${YELLOW}Destroying infrastructure...${NC}"

cd infra
npx cdk destroy --force

cd ..

echo ""
echo -e "${GREEN}✅ All resources deleted${NC}"
echo ""
echo "Cleanup complete! You can safely delete this directory now."
echo ""

# Remove deployment artifacts
rm -f outputs.json DEPLOYED_URLS.txt

echo -e "${GREEN}Local deployment artifacts removed.${NC}"
echo ""
