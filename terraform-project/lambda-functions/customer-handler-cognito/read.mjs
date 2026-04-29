import { DynamoDBClient } from '@aws-sdk/client-dynamodb';
import { DynamoDBDocumentClient, GetCommand, ScanCommand } from '@aws-sdk/lib-dynamodb';

const client = new DynamoDBClient({});
const docClient = DynamoDBDocumentClient.from(client);
const TABLE_NAME = process.env.TABLE_NAME || 'Customers';
const ALLOWED_ORIGIN = process.env.ALLOWED_ORIGIN || '*';

const headers = {
  'Content-Type': 'application/json',
  'Access-Control-Allow-Origin': ALLOWED_ORIGIN,
  'Access-Control-Allow-Headers': 'Content-Type,Authorization',
  'Access-Control-Allow-Methods': 'OPTIONS,GET'
};

export const handler = async (event) => {
  if (event.httpMethod === 'OPTIONS') {
    return { statusCode: 200, headers, body: '' };
  }
  try {
    const customerId = event.pathParameters?.customerId;
    if (customerId) {
      const result = await docClient.send(new GetCommand({ TableName: TABLE_NAME, Key: { customerId } }));
      if (!result.Item) {
        return { statusCode: 404, headers, body: JSON.stringify({ error: 'Customer not found' }) };
      }
      return { statusCode: 200, headers, body: JSON.stringify(result.Item) };
    }
    const result = await docClient.send(new ScanCommand({ TableName: TABLE_NAME }));
    return { statusCode: 200, headers, body: JSON.stringify(result.Items || []) };
  } catch (error) {
    console.error('Read error:', error);
    return { statusCode: 500, headers, body: JSON.stringify({ error: 'Failed to read customers' }) };
  }
};
