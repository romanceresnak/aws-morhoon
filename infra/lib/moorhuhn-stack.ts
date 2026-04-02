import * as cdk from 'aws-cdk-lib';
import { Construct } from 'constructs';
import * as s3 from 'aws-cdk-lib/aws-s3';
import * as cloudfront from 'aws-cdk-lib/aws-cloudfront';
import * as origins from 'aws-cdk-lib/aws-cloudfront-origins';
import * as dynamodb from 'aws-cdk-lib/aws-dynamodb';
import * as lambda from 'aws-cdk-lib/aws-lambda';
import * as apigateway from 'aws-cdk-lib/aws-apigateway';
import * as sns from 'aws-cdk-lib/aws-sns';
import * as sqs from 'aws-cdk-lib/aws-sqs';
import * as subscriptions from 'aws-cdk-lib/aws-sns-subscriptions';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as s3deploy from 'aws-cdk-lib/aws-s3-deployment';
import { NodejsFunction } from 'aws-cdk-lib/aws-lambda-nodejs';

export class MoorhuhnStack extends cdk.Stack {
  constructor(scope: Construct, id: string, props?: cdk.StackProps) {
    super(scope, id, props);

    // ============================================
    // 1. DynamoDB Table - Leaderboard & Profiles
    // ============================================
    const scoresTable = new dynamodb.Table(this, 'MoorhuhnScores', {
      tableName: 'MoorhuhnScores',
      partitionKey: {
        name: 'userId',
        type: dynamodb.AttributeType.STRING,
      },
      sortKey: {
        name: 'timestamp',
        type: dynamodb.AttributeType.NUMBER,
      },
      billingMode: dynamodb.BillingMode.PAY_PER_REQUEST, // On-demand pricing
      removalPolicy: cdk.RemovalPolicy.RETAIN, // Keep data on stack deletion
      pointInTimeRecovery: true,
      encryption: dynamodb.TableEncryption.AWS_MANAGED,
    });

    // Global Secondary Index for Leaderboard (sorted by score)
    scoresTable.addGlobalSecondaryIndex({
      indexName: 'ScoreIndex',
      partitionKey: {
        name: 'gameMode',
        type: dynamodb.AttributeType.STRING,
      },
      sortKey: {
        name: 'score',
        type: dynamodb.AttributeType.NUMBER,
      },
      projectionType: dynamodb.ProjectionType.ALL,
    });

    // ============================================
    // 2. SNS Topic - Notifications
    // ============================================
    const recordTopic = new sns.Topic(this, 'MoorhuhnRecordTopic', {
      topicName: 'moorhuhn-new-records',
      displayName: 'Moorhuhn New Record Notifications',
    });

    // DLQ for failed notifications
    const notificationDLQ = new sqs.Queue(this, 'NotificationDLQ', {
      queueName: 'moorhuhn-notification-dlq',
      retentionPeriod: cdk.Duration.days(14),
    });

    // ============================================
    // 3. Lambda Functions
    // ============================================

    // Shared Lambda Layer (if needed for common dependencies)
    const commonLayer = new lambda.LayerVersion(this, 'CommonLayer', {
      code: lambda.Code.fromAsset('../backend/layers/common'),
      compatibleRuntimes: [lambda.Runtime.NODEJS_20_X],
      description: 'Common utilities for Moorhuhn lambdas',
    });

    // Submit Score Lambda
    const submitScoreLambda = new lambda.Function(this, 'SubmitScoreFunction', {
      functionName: 'moorhuhn-submit-score',
      runtime: lambda.Runtime.NODEJS_20_X,
      handler: 'index.handler',
      code: lambda.Code.fromAsset('../backend/submit_score'),
      environment: {
        TABLE_NAME: scoresTable.tableName,
        TOPIC_ARN: recordTopic.topicArn,
        MAX_SCORE_PER_SECOND: '500', // Anti-cheat: max 500 points/second
      },
      timeout: cdk.Duration.seconds(10),
      memorySize: 256,
    });

    // Get Leaderboard Lambda
    const getLeaderboardLambda = new lambda.Function(this, 'GetLeaderboardFunction', {
      functionName: 'moorhuhn-get-leaderboard',
      runtime: lambda.Runtime.NODEJS_20_X,
      handler: 'index.handler',
      code: lambda.Code.fromAsset('../backend/get_leaderboard'),
      environment: {
        TABLE_NAME: scoresTable.tableName,
        INDEX_NAME: 'ScoreIndex',
      },
      timeout: cdk.Duration.seconds(5),
      memorySize: 128,
    });

    // Grant permissions
    scoresTable.grantReadWriteData(submitScoreLambda);
    scoresTable.grantReadData(getLeaderboardLambda);
    recordTopic.grantPublish(submitScoreLambda);

    // ============================================
    // 4. API Gateway
    // ============================================
    const api = new apigateway.RestApi(this, 'MoorhuhnAPI', {
      restApiName: 'Moorhuhn Game API',
      description: 'API for Moorhuhn game backend',
      deployOptions: {
        stageName: 'prod',
        throttlingRateLimit: 1000, // requests per second
        throttlingBurstLimit: 2000,
        metricsEnabled: true,
      },
      defaultCorsPreflightOptions: {
        allowOrigins: apigateway.Cors.ALL_ORIGINS,
        allowMethods: apigateway.Cors.ALL_METHODS,
        allowHeaders: ['Content-Type', 'Authorization'],
        maxAge: cdk.Duration.hours(1),
      },
    });

    // API Resources
    const gameResource = api.root.addResource('game');
    const scoreResource = gameResource.addResource('score');
    const leaderboardResource = gameResource.addResource('leaderboard');

    // POST /game/score - Submit score
    scoreResource.addMethod(
      'POST',
      new apigateway.LambdaIntegration(submitScoreLambda, {
        proxy: true,
      }),
      {
        apiKeyRequired: false,
        requestValidator: new apigateway.RequestValidator(this, 'ScoreValidator', {
          restApi: api,
          validateRequestBody: true,
          validateRequestParameters: false,
        }),
        requestModels: {
          'application/json': new apigateway.Model(this, 'ScoreModel', {
            restApi: api,
            contentType: 'application/json',
            schema: {
              type: apigateway.JsonSchemaType.OBJECT,
              required: ['userId', 'score', 'gameTime'],
              properties: {
                userId: { type: apigateway.JsonSchemaType.STRING },
                score: { type: apigateway.JsonSchemaType.INTEGER },
                gameTime: { type: apigateway.JsonSchemaType.INTEGER },
                metadata: { type: apigateway.JsonSchemaType.OBJECT },
              },
            },
          }),
        },
      }
    );

    // GET /game/leaderboard - Get top scores
    leaderboardResource.addMethod(
      'GET',
      new apigateway.LambdaIntegration(getLeaderboardLambda, {
        proxy: true,
      })
    );

    // ============================================
    // 5. S3 Bucket for Frontend
    // ============================================
    const websiteBucket = new s3.Bucket(this, 'MoorhuhnWebsiteBucket', {
      bucketName: `moorhuhn-game-${this.account}`,
      publicReadAccess: false,
      blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
      encryption: s3.BucketEncryption.S3_MANAGED,
      removalPolicy: cdk.RemovalPolicy.DESTROY,
      autoDeleteObjects: true,
      versioned: false,
    });

    // ============================================
    // 6. CloudFront Distribution
    // ============================================
    const oai = new cloudfront.OriginAccessIdentity(this, 'OAI', {
      comment: 'OAI for Moorhuhn S3 bucket',
    });

    websiteBucket.grantRead(oai);

    const distribution = new cloudfront.Distribution(this, 'MoorhuhnDistribution', {
      defaultBehavior: {
        origin: new origins.S3Origin(websiteBucket, {
          originAccessIdentity: oai,
        }),
        viewerProtocolPolicy: cloudfront.ViewerProtocolPolicy.REDIRECT_TO_HTTPS,
        allowedMethods: cloudfront.AllowedMethods.ALLOW_GET_HEAD,
        cachedMethods: cloudfront.CachedMethods.CACHE_GET_HEAD,
        compress: true,
        cachePolicy: cloudfront.CachePolicy.CACHING_OPTIMIZED,
      },
      defaultRootObject: 'index.html',
      errorResponses: [
        {
          httpStatus: 404,
          responseHttpStatus: 200,
          responsePagePath: '/index.html',
          ttl: cdk.Duration.seconds(0),
        },
      ],
      priceClass: cloudfront.PriceClass.PRICE_CLASS_100, // US, Europe, Israel
      comment: 'Moorhuhn Game Distribution',
    });

    // ============================================
    // 7. Outputs
    // ============================================
    new cdk.CfnOutput(this, 'WebsiteURL', {
      value: `https://${distribution.distributionDomainName}`,
      description: 'CloudFront URL for the game',
    });

    new cdk.CfnOutput(this, 'ApiEndpoint', {
      value: api.url,
      description: 'API Gateway endpoint',
    });

    new cdk.CfnOutput(this, 'DynamoDBTableName', {
      value: scoresTable.tableName,
      description: 'DynamoDB table for scores',
    });

    new cdk.CfnOutput(this, 'S3BucketName', {
      value: websiteBucket.bucketName,
      description: 'S3 bucket for frontend assets',
    });

    new cdk.CfnOutput(this, 'DistributionId', {
      value: distribution.distributionId,
      description: 'CloudFront distribution ID',
    });
  }
}
