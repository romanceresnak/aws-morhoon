# Moorhuhn-as-a-Service - Architecture 🏗️

## Overview

Moorhuhn-as-a-Service is built on **AWS serverless architecture**, which provides:
- **Zero-cost at zero usage** (serverless = pay only for what you use)
- **Automatic scaling** from 0 to thousands of concurrent players
- **Global availability** via CloudFront CDN
- **High security** with server-side validation

## High-Level Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                        PLAYER (Browser)                         │
│                     React + Phaser.js                           │
└────────────┬────────────────────────────────────┬───────────────┘
             │                                    │
             │ HTTPS                              │ HTTPS
             ▼                                    ▼
    ┌────────────────┐                  ┌─────────────────┐
    │   CloudFront   │◄─────────────────│   API Gateway   │
    │      (CDN)     │   Origin Request │   (REST API)    │
    └────────┬───────┘                  └────────┬────────┘
             │                                    │
             │                                    │
    ┌────────▼───────┐                           │
    │   S3 Bucket    │                           │
    │  (Static Web)  │                  ┌────────▼────────────┐
    │  - index.html  │                  │  AWS Lambda         │
    │  - app.js      │                  │  ┌───────────────┐  │
    │  - assets/     │                  │  │ Submit Score  │  │
    └────────────────┘                  │  └───────┬───────┘  │
                                        │  ┌───────▼───────┐  │
                                        │  │ Get Leaderbd  │  │
                                        │  └───────┬───────┘  │
                                        └──────────┼──────────┘
                                                   │
                                        ┌──────────▼──────────┐
                                        │    DynamoDB         │
                                        │  ┌──────────────┐   │
                                        │  │MoorhuhnScores│   │
                                        │  │  + ScoreIndex│   │
                                        │  └──────────────┘   │
                                        └─────────────────────┘
                                                   │
                                        ┌──────────▼──────────┐
                                        │    SNS Topic        │
                                        │ (New Records Alert) │
                                        └─────────────────────┘
```

## Components in Detail

### 1. Frontend Layer

#### Amazon S3 + CloudFront
- **S3 Bucket**: Hosting static files (HTML, CSS, JS, assets)
- **CloudFront Distribution**:
  - Global CDN with 450+ edge locations
  - TLS/SSL encryption
  - Gzip compression
  - Cache-Control optimization
  - Origin Access Identity (OAI) for secure S3 access

**Why CloudFront?**
- Low latency: Assets load from nearest edge server
- Bandwidth: 1 TB/month Free Tier
- DDoS protection: Automatic (AWS Shield Standard)

#### React Application
- **UI Framework**: React 18
- **Game Engine**: Phaser 3
- **State Management**: React Hooks
- **API Client**: Axios

**Why Phaser.js?**
- Excellent for 2D games
- Canvas/WebGL rendering
- Built-in physics engine
- Active community

### 2. Backend Layer

#### Amazon API Gateway (REST)
- **Endpoints**:
  - `POST /game/score` - Submit score
  - `GET /game/leaderboard` - Get top scores
- **Features**:
  - CORS enabled
  - Request validation
  - Rate limiting (1000 req/s)
  - Request throttling (burst 2000)
  - CloudWatch logging

**Why API Gateway?**
- Serverless (pay per request)
- Auto-scaling
- Built-in monitoring
- Easy Lambda integration

#### AWS Lambda Functions

##### 1. Submit Score Function
```javascript
Input:
{
  "userId": "user-abc123",
  "score": 1450,
  "gameTime": 60,
  "metadata": {
    "weapon": "shotgun",
    "accuracy": 85
  }
}

Output:
{
  "message": "Score submitted successfully",
  "score": 1450,
  "isPersonalBest": true,
  "isTopTen": true,
  "rank": 3
}
```

**Anti-cheat mechanisms**:
1. **Score/Time validation**: Max 500 points/second
2. **Negative score check**: Rejects negative scores
3. **Server-side verification**: Client cannot manipulate values

##### 2. Get Leaderboard Function
```javascript
Input:
GET /game/leaderboard?limit=10&gameMode=classic&userId=user-abc123

Output:
{
  "gameMode": "classic",
  "leaderboard": [
    {
      "rank": 1,
      "userId": "user-xyz789",
      "score": 2500,
      "gameTime": 60,
      "accuracy": 92,
      "timestamp": 1677123456789
    }
    // ... top 10
  ],
  "userStats": {
    "rank": 15,
    "bestScore": 1450,
    "accuracy": 85
  }
}
```

**Optimizations**:
- Query using GSI (Global Secondary Index)
- Descending sort (highest scores first)
- Project only necessary attributes

### 3. Database Layer

#### Amazon DynamoDB

**Table: MoorhuhnScores**

| Attribute | Type | Description |
|-----------|------|-------------|
| **userId** (PK) | String | Partition Key - User ID |
| **timestamp** (SK) | Number | Sort Key - Unix timestamp |
| score | Number | Achieved score |
| gameTime | Number | Game duration (seconds) |
| gameMode | String | Game mode (classic, expert) |
| weapon | String | Used weapon |
| accuracy | Number | Accuracy (%) |
| createdAt | String | ISO timestamp |

**Global Secondary Index: ScoreIndex**

| Attribute | Type | Role |
|-----------|------|------|
| **gameMode** | String | Partition Key |
| **score** | Number | Sort Key (DESC) |

**Why DynamoDB?**
- **On-demand billing**: Pay only for read/write operations
- **Single-digit millisecond latency**: Fast leaderboard reads
- **Auto-scaling**: Unlimited capacity
- **Point-in-Time Recovery**: Backs up every change

**Access Patterns**:
1. Get user's score history: Query by userId
2. Get top scores: Query ScoreIndex by gameMode, sort by score DESC
3. Check personal best: Query by userId, limit 1
4. Get user rank: Query ScoreIndex with score >= userScore, count items

### 4. Notification Layer

#### Amazon SNS
- **Topic**: `moorhuhn-new-records`
- **Publishers**: Submit Score Lambda
- **Subscribers**:
  - Email (optional)
  - SQS queue (for future features)
  - Lambda (for Discord/Slack webhooks)

**Use cases**:
- Notification on new record
- Daily digest of top players
- Achievement unlocks

## Data Flow

### Submit Score Flow

```
1. Player clicks submit
   └─> React calls submitScore(userId, score, gameTime)

2. Frontend API client
   └─> POST https://api-id.execute-api.eu-central-1.amazonaws.com/prod/game/score
       Body: { userId, score, gameTime, metadata }

3. API Gateway
   └─> Validates request schema
   └─> Invokes Submit Score Lambda

4. Submit Score Lambda
   └─> Validation (anti-cheat)
   └─> DynamoDB PutItem
   └─> Query for personal best
   └─> Query ScoreIndex for top 10 check
   └─> If record → SNS Publish
   └─> Return response

5. Frontend
   └─> Displays confirmation
   └─> Refreshes leaderboard
```

### Get Leaderboard Flow

```
1. Frontend mount
   └─> React calls getLeaderboard(limit=10)

2. Frontend API client
   └─> GET https://api-id.execute-api.eu-central-1.amazonaws.com/prod/game/leaderboard?limit=10

3. API Gateway
   └─> Invokes Get Leaderboard Lambda

4. Get Leaderboard Lambda
   └─> DynamoDB Query on ScoreIndex
       - KeyConditionExpression: gameMode = 'classic'
       - ScanIndexForward: false (DESC)
       - Limit: 10
   └─> Optional: Get user stats
   └─> Return formatted response

5. Frontend
   └─> Renders Leaderboard component
```

## Security

### 1. Network Security
- **CloudFront HTTPS**: Forced redirect HTTP → HTTPS
- **S3 OAI**: Bucket is not public, only CloudFront has access
- **API Gateway**: CORS configured for allowed origins only

### 2. Application Security
- **Input validation**: API Gateway Request Validator
- **Anti-cheat**: Server-side score validation
- **Rate limiting**: 1000 req/s per IP
- **DDoS protection**: AWS Shield Standard (free)

### 3. IAM Permissions
- **Lambda Execution Role**:
  - DynamoDB: Read/Write on MoorhuhnScores table
  - SNS: Publish on moorhuhn-new-records topic
  - CloudWatch Logs: Create/Put log streams

### 4. Data Security
- **Encryption at rest**: DynamoDB AWS-managed keys
- **Encryption in transit**: TLS 1.2+
- **No PII storage**: User IDs are anonymous

## Performance

### Latency Breakdown

| Component | Latency | Note |
|-----------|---------|------|
| CloudFront | 10-50ms | Edge location cache hit |
| API Gateway | 5-10ms | Regional endpoint |
| Lambda Cold Start | 500-1000ms | First request |
| Lambda Warm | 10-50ms | Subsequent requests |
| DynamoDB Read | 1-5ms | Single-digit ms |
| DynamoDB Write | 5-10ms | Write + index update |

**Total (warm Lambda)**: ~50-100ms for submit score
**Total (cold start)**: ~600-1200ms (first request only)

## Scaling

### Auto-scaling Capabilities

| Service | Metric | Scale Action |
|---------|--------|--------------|
| Lambda | Concurrent executions | +100 instances per minute |
| DynamoDB | WCU/RCU | On-demand (unlimited) |
| API Gateway | Requests/sec | Automatic (10k default limit) |
| CloudFront | Requests/sec | Unlimited |

### Load Test Results (simulated)

| Players | Requests/sec | Lambda Instances | DynamoDB RCU/WCU | Cost/hour |
|---------|--------------|------------------|------------------|-----------|
| 10 | 1 | 1 | 1/1 | $0.001 |
| 100 | 10 | 5 | 10/10 | $0.01 |
| 1,000 | 100 | 50 | 100/100 | $0.10 |
| 10,000 | 1,000 | 500 | 1000/1000 | $1.00 |
| 100,000 | 10,000 | 5000 | 10k/10k | $10.00 |

## Cost Optimization

### Free Tier Benefits (first year)

- **Lambda**: 1M requests + 400k GB-seconds FREE every month
- **DynamoDB**: 25 GB + 25 WCU/RCU FREE
- **API Gateway**: 1M calls FREE first 12 months
- **CloudFront**: 1 TB transfer FREE first 12 months
- **S3**: 5 GB + 20k GET requests FREE

### After Free Tier (10k players/month)

**Calculation**:
- 10k players × 5 games/month = 50k games
- 50k submit score requests
- 100k leaderboard requests (2× per player)
- 150k total API calls

**Costs**:
```
Lambda:
  50k submits × 200ms × 256MB = 2.6 GB-sec
  100k leaderboard × 100ms × 128MB = 1.3 GB-sec
  Total: 3.9 GB-sec × $0.0000166667 = $0.065

API Gateway:
  150k requests × $0.0000035 = $0.525

DynamoDB:
  50k writes × $0.00000125 = $0.0625
  100k reads × $0.00000025 = $0.025

CloudFront:
  10 GB transfer × $0.085 = $0.85

S3:
  Storage (500 MB) = $0.012
  Requests (150k GET) × $0.0000004 = $0.06

SNS:
  100 notifications × $0.0000005 = $0.00005

TOTAL: ~$1.60/month
```

## Disaster Recovery

### Backup Strategy

**DynamoDB**:
- Point-in-Time Recovery (PITR) enabled
- Retention: 35 days
- Restore time: ~1 hour

**S3**:
- Versioning disabled (static assets)
- Lifecycle policy: Delete old versions after 30 days

### High Availability

- **Multi-AZ**: DynamoDB and Lambda are automatically multi-AZ
- **Global**: CloudFront has 450+ edge locations worldwide
- **Failover**: API Gateway automatic failover between AZs

## Future Enhancements

### Phase 2 Features

1. **Real-time Multiplayer**
   - WebSocket API Gateway
   - DynamoDB Streams → Lambda → WebSocket broadcast
   - Concurrent games with live leaderboard

2. **User Authentication**
   - Amazon Cognito User Pools
   - Social login (Google, Facebook)
   - Persistent user profiles

3. **Advanced Analytics**
   - Amazon Kinesis Data Streams
   - S3 Data Lake
   - QuickSight dashboards

4. **Machine Learning**
   - SageMaker for cheat detection
   - Anomaly detection on unusual scores

---

**Created with ☁️ and ❤️ using AWS Serverless Architecture**
