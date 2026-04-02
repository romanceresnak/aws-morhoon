# Moorhuhn-as-a-Service (MaaS) 🦃

Classic Moorhuhn game built on modern AWS serverless architecture.

## ⚡ Quick Start

### Deploy (1 command):
```bash
./setup-and-deploy.sh
```

**That's it!** The script automatically:
- ✅ Installs dependencies
- ✅ Deploys AWS infrastructure (Lambda, DynamoDB, API Gateway, CloudFront)
- ✅ Builds and uploads frontend
- ✅ Opens the game in browser

**Time: ~5 minutes**

---

## 📋 Prerequisites

1. **AWS Account** (Free Tier is enough)
2. **AWS CLI** configured: `aws configure`
3. **Node.js 18+** ([nodejs.org](https://nodejs.org))

---

## 🏗️ Architecture

```
Player (Browser)
    ↓
CloudFront (CDN) → S3 (Frontend)
    ↓
API Gateway (REST)
    ↓
AWS Lambda (Logic + validation)
    ↓
DynamoDB (Leaderboard)
    ↓
SNS (Notifications)
```

**Serverless = pay only for what you use**

---

## 🎮 Features

- ✅ **Fullscreen game** - pixel-art chickens
- ✅ **4 chicken types**:
  - 🥇 Golden giant (300 points, slow)
  - 🥈 Large brown (150 points)
  - 🥉 Normal (100 points)
  - ⚪ Small white (50 points, fast!)
- ✅ **Real-time leaderboard** - Top 10 players
- ✅ **Anti-cheat** server-side validation
- ✅ **Auto-scaling** - 0 → 100,000 players

---

## 📁 Structure

```
moorhuhn-cloud/
├── setup-and-deploy.sh  # ⚡ Main deployment script
├── cleanup.sh          # 🗑️  Delete everything from AWS
│
├── frontend/           # React + Phaser.js
│   ├── src/
│   │   ├── game/MoorhuhnGame.js  # Phaser game logic
│   │   └── utils/api.js          # API client
│   └── package.json
│
├── backend/           # Lambda functions
│   ├── submit_score/  # Validation + storage
│   └── get_leaderboard/  # Top 10
│
└── infra/            # AWS CDK (TypeScript)
    └── lib/moorhuhn-stack.ts
```

---

## 🚀 Technologies

| Layer | Technology |
|-------|-----------|
| **Frontend** | React 18 + Phaser 3 |
| **Hosting** | S3 + CloudFront CDN |
| **API** | AWS API Gateway (REST) |
| **Compute** | AWS Lambda (Node.js 20) |
| **Database** | Amazon DynamoDB |
| **IaC** | AWS CDK (TypeScript) |

---

## 💰 Cost

- **0-1000 players/day**: ~$0 (Free Tier)
- **10,000 players/month**: ~$1.60
- **No players**: $0 (serverless!)

---

## 🗑️ Cleanup

Delete all AWS resources:
```bash
./cleanup.sh
```

**Warning:** Removes everything including DynamoDB data!

---

## 📚 Documentation

- [ARCHITECTURE.md](ARCHITECTURE.md) - Detailed architecture and flow

---

## 🎯 Development

```bash
# Frontend local
cd frontend && npm start

# CDK preview
cd infra && npm run synth

# Manual deploy
cd infra && npm run deploy
```

---

## 🔍 Monitoring

```bash
# Lambda logs
aws logs tail /aws/lambda/moorhuhn-submit-score --follow

# DynamoDB scores
aws dynamodb scan --table-name MoorhuhnScores --limit 10

# Test API
curl https://YOUR-API-URL/game/leaderboard
```

---

**Developed with ☁️ and ❤️ using AWS Serverless**
