import { DynamoDBClient } from '@aws-sdk/client-dynamodb';
import {
  DynamoDBDocumentClient, PutCommand, GetCommand,
  ScanCommand, UpdateCommand, DeleteCommand
} from '@aws-sdk/lib-dynamodb';
import { randomUUID } from 'crypto';

const client = new DynamoDBClient({});
const docClient = DynamoDBDocumentClient.from(client);
const TABLE_NAME = process.env.TABLE_NAME || 'Customers';
const ALLOWED_ORIGIN = process.env.ALLOWED_ORIGIN || '*';

// ---------------------------------------------------------------------------
// Extract authenticated user from ALB-injected OIDC JWT header
// ---------------------------------------------------------------------------
function getUserFromHeaders(headers) {
  const oidcData =
    headers['x-amzn-oidc-data'] ||
    headers['X-Amzn-Oidc-Data'] ||
    null;
  if (!oidcData) return null;
  try {
    const payload = JSON.parse(
      Buffer.from(oidcData.split('.')[1], 'base64url').toString()
    );
    return {
      email: payload.email || payload.preferred_username || 'unknown',
      name: payload.name || payload.email || 'unknown',
      sub: payload.sub
    };
  } catch (e) {
    console.error('Failed to parse OIDC data:', e);
    return null;
  }
}

const corsHeaders = {
  'Content-Type': 'application/json',
  'Access-Control-Allow-Origin': ALLOWED_ORIGIN,
  'Access-Control-Allow-Headers': 'Content-Type',
  'Access-Control-Allow-Methods': 'GET,POST,PUT,DELETE,OPTIONS'
};

export const handler = async (event) => {
  const method = event.httpMethod;
  const path = event.path;

  // CORS pre-flight
  if (method === 'OPTIONS') {
    return { statusCode: 200, headers: corsHeaders, body: '' };
  }

  // Authenticate
  const user = getUserFromHeaders(event.headers || {});
  if (!user) {
    return {
      statusCode: 401,
      headers: corsHeaders,
      body: JSON.stringify({ error: 'Unauthorized – no OIDC data from ALB' })
    };
  }

  // GET /api/me – return current user info to the React app
  if (method === 'GET' && path === '/api/me') {
    return { statusCode: 200, headers: corsHeaders, body: JSON.stringify(user) };
  }

  // Extract customerId from /api/customers/{id}
  const idMatch = path.match(/^\/api\/customers\/(.+)$/);
  const customerId = idMatch ? idMatch[1] : null;

  try {
    // POST /api/customers
    if (method === 'POST' && path === '/api/customers') {
      const body = JSON.parse(event.body);
      const item = {
        customerId: randomUUID(),
        firstName: body.firstName,
        lastName: body.lastName,
        email: body.email,
        phone: body.phone || '',
        company: body.company || '',
        createdBy: user.email,
        createdAt: new Date().toISOString(),
        updatedAt: new Date().toISOString()
      };
      await docClient.send(new PutCommand({ TableName: TABLE_NAME, Item: item }));
      return { statusCode: 201, headers: corsHeaders, body: JSON.stringify(item) };
    }

    // GET /api/customers
    if (method === 'GET' && path === '/api/customers') {
      const result = await docClient.send(new ScanCommand({ TableName: TABLE_NAME }));
      return { statusCode: 200, headers: corsHeaders, body: JSON.stringify(result.Items || []) };
    }

    // GET /api/customers/{id}
    if (method === 'GET' && customerId) {
      const result = await docClient.send(new GetCommand({ TableName: TABLE_NAME, Key: { customerId } }));
      if (!result.Item) {
        return { statusCode: 404, headers: corsHeaders, body: JSON.stringify({ error: 'Not found' }) };
      }
      return { statusCode: 200, headers: corsHeaders, body: JSON.stringify(result.Item) };
    }

    // PUT /api/customers/{id}
    if (method === 'PUT' && customerId) {
      const body = JSON.parse(event.body);
      const result = await docClient.send(new UpdateCommand({
        TableName: TABLE_NAME,
        Key: { customerId },
        UpdateExpression: 'SET firstName=:fn, lastName=:ln, email=:em, phone=:ph, company=:co, updatedAt=:ua, updatedBy=:ub',
        ExpressionAttributeValues: {
          ':fn': body.firstName, ':ln': body.lastName, ':em': body.email,
          ':ph': body.phone || '', ':co': body.company || '',
          ':ua': new Date().toISOString(), ':ub': user.email
        },
        ReturnValues: 'ALL_NEW'
      }));
      return { statusCode: 200, headers: corsHeaders, body: JSON.stringify(result.Attributes) };
    }

    // DELETE /api/customers/{id}
    if (method === 'DELETE' && customerId) {
      await docClient.send(new DeleteCommand({ TableName: TABLE_NAME, Key: { customerId } }));
      return { statusCode: 200, headers: corsHeaders, body: JSON.stringify({ message: 'Deleted' }) };
    }

    return { statusCode: 404, headers: corsHeaders, body: JSON.stringify({ error: 'Route not found' }) };
  } catch (error) {
    console.error('Error:', error);
    return { statusCode: 500, headers: corsHeaders, body: JSON.stringify({ error: 'Internal server error' }) };
  }
};
