/**
 * Lambda: Token Exchange
 * Purpose: Securely exchange auth code for tokens using Cognito client secret
 * 
 * Flow:
 * 1. React sends auth code to /auth/token
 * 2. Lambda uses CLIENT_SECRET to get tokens from Cognito
 * 3. Lambda returns tokens to React
 * 4. React stores tokens and is now authenticated
 */

import https from 'https';
import querystring from 'querystring';

const COGNITO_DOMAIN = process.env.COGNITO_DOMAIN;
const CLIENT_ID = process.env.CLIENT_ID;
const CLIENT_SECRET = process.env.CLIENT_SECRET;
const REDIRECT_URI = process.env.REDIRECT_URI;
const INTERNAL_DOMAIN = process.env.INTERNAL_DOMAIN;

/**
 * Make HTTPS POST request
 */
function httpsPost(host, path, postData) {
  return new Promise((resolve, reject) => {
    const options = {
      host,
      path,
      method: 'POST',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
        'Content-Length': Buffer.byteLength(postData),
      },
    };

    const req = https.request(options, (res) => {
      let body = '';
      res.on('data', (chunk) => { body += chunk; });
      res.on('end', () => {
        try {
          resolve({
            statusCode: res.statusCode,
            body: JSON.parse(body),
          });
        } catch (e) {
          reject(new Error(`Failed to parse response: ${body}`));
        }
      });
    });

    req.on('error', reject);
    req.write(postData);
    req.end();
  });
}

export const handler = async (event) => {
  console.log('📌 Token exchange request:', { method: event.httpMethod, body: !!event.body });

  // Handle CORS preflight
  if (event.httpMethod === 'OPTIONS') {
    return {
      statusCode: 200,
      headers: {
        'Access-Control-Allow-Origin': `https://${INTERNAL_DOMAIN}`,
        'Access-Control-Allow-Methods': 'POST, OPTIONS',
        'Access-Control-Allow-Headers': 'Content-Type',
      },
      body: '',
    };
  }

  if (event.httpMethod !== 'POST') {
    return {
      statusCode: 405,
      body: JSON.stringify({ error: 'Method not allowed' }),
    };
  }

  try {
    const body = JSON.parse(event.body);
    const { code } = body;

    if (!code) {
      return {
        statusCode: 400,
        body: JSON.stringify({ error: 'Missing auth code' }),
      };
    }

    console.log('🔐 Exchanging code for tokens...');

    // Exchange code for tokens using CLIENT_SECRET
    const tokenPostData = querystring.stringify({
      grant_type: 'authorization_code',
      client_id: CLIENT_ID,
      client_secret: CLIENT_SECRET,
      code,
      redirect_uri: REDIRECT_URI,
    });

    const response = await httpsPost(
      COGNITO_DOMAIN,
      '/oauth2/token',
      tokenPostData
    );

    if (response.statusCode !== 200) {
      console.error('❌ Token exchange failed:', response.body);
      return {
        statusCode: response.statusCode,
        headers: {
          'Access-Control-Allow-Origin': `https://${INTERNAL_DOMAIN}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          error: response.body.error || 'Token exchange failed',
          error_description: response.body.error_description,
        }),
      };
    }

    console.log('✅ Token exchange successful');

    return {
      statusCode: 200,
      headers: {
        'Access-Control-Allow-Origin': `https://${INTERNAL_DOMAIN}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(response.body),
    };
  } catch (error) {
    console.error('❌ Token exchange error:', error);
    return {
      statusCode: 500,
      headers: {
        'Access-Control-Allow-Origin': `https://${INTERNAL_DOMAIN}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        error: 'Internal server error',
        message: error.message,
      }),
    };
  }
};
