import { DynamoDBClient } from '@aws-sdk/client-dynamodb';
import { DynamoDBDocumentClient, DeleteCommand } from '@aws-sdk/lib-dynamodb';

const client = new DynamoDBClient({});
const docClient = DynamoDBDocumentClient.from(client);
const TABLE_NAME = process.env.TABLE_NAME || 'Customers';
const ALLOWED_ORIGIN = process.env.ALLOWED_ORIGIN || '*';

const headers = {
  'Content-Type': 'application/json',
  'Access-Control-Allow-Origin': ALLOWED_ORIGIN,
  'Access-Control-Allow-Headers': 'Content-Type,Authorization',
  'Access-Control-Allow-Methods': 'OPTIONS,DELETE'
};

export const handler = async (event) => {
  if (event.httpMethod === 'OPTIONS') {
    return { statusCode: 200, headers, body: '' };
  }
  try {
    const customerId = event.pathParameters?.customerId;
    await docClient.send(new DeleteCommand({ TableName: TABLE_NAME, Key: { customerId } }));
    return { statusCode: 200, headers, body: JSON.stringify({ message: 'Customer deleted successfully' }) };
  } catch (error) {
    console.error('Delete error:', error);
    return { statusCode: 500, headers, body: JSON.stringify({ error: 'Failed to delete customer' }) };
  }
};
