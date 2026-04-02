#!/usr/bin/env node
/// <reference types="node" />
import 'source-map-support/register';
import * as cdk from 'aws-cdk-lib';
import { MoorhuhnStack } from '../lib/moorhuhn-stack';

const app = new cdk.App();

new MoorhuhnStack(app, 'MoorhuhnStack', {
  env: {
    account: process.env.CDK_DEFAULT_ACCOUNT,
    region: process.env.CDK_DEFAULT_REGION || 'eu-central-1',
  },
  description: 'Moorhuhn-as-a-Service - Serverless Game Infrastructure',
  tags: {
    Project: 'Moorhuhn',
    Environment: 'Production',
    ManagedBy: 'CDK',
  },
});

app.synth();
