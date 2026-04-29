import { DynamoDBClient } from '@aws-sdk/client-dynamodb';
import { DynamoDBDocumentClient, UpdateCommand } from '@aws-sdk/lib-dynamodb';

const client = new DynamoDBClient({});
const docClient = DynamoDBDocumentClient.from(client);
const TABLE_NAME = process.env.TABLE_NAME || 'Customers';
const ALLOWED_ORIGIN = process.env.ALLOWED_ORIGIN || '*';

const headers = {
  'Content-Type': 'application/json',
  'Access-Control-Allow-Origin': ALLOWED_ORIGIN,
  'Access-Control-Allow-Headers': 'Content-Type,Authorization',
  'Access-Control-Allow-Methods': 'OPTIONS,PUT'
};

export const handler = async (event) => {
  if (event.httpMethod === 'OPTIONS') {
    return { statusCode: 200, headers, body: '' };
  }
  try {
    const customerId = event.pathParameters?.customerId;
    const body = JSON.parse(event.body);
    const result = await docClient.send(new UpdateCommand({
      TableName: TABLE_NAME,
      Key: { customerId },
      UpdateExpression: 'SET firstName=:fn, lastName=:ln, email=:em, phone=:ph, company=:co, updatedAt=:ua',
      ExpressionAttributeValues: {
        ':fn': body.firstName,
        ':ln': body.lastName,
        ':em': body.email,
        ':ph': body.phone || '',
        ':co': body.company || '',
        ':ua': new Date().toISOString()
      },
      ReturnValues: 'ALL_NEW'
    }));
    return { statusCode: 200, headers, body: JSON.stringify(result.Attributes) };
  } catch (error) {
    console.error('Update error:', error);
    return { statusCode: 500, headers, body: JSON.stringify({ error: 'Failed to update customer' }) };
  }
};
