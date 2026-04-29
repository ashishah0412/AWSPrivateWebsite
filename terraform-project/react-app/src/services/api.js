const AUTH_MODE = process.env.REACT_APP_AUTH_MODE || 'cognito';
const API_BASE  = process.env.REACT_APP_API_BASE_URL || '/api';

async function apiRequest(path, method = 'GET', body = null, token = null) {
  const headers = { 'Content-Type': 'application/json' };

  // Option A (Cognito) → Bearer token; Option B (ALB) → cookie
  if (AUTH_MODE === 'cognito' && token) {
    headers['Authorization'] = `Bearer ${token}`;
  }

  const config = { method, headers, credentials: 'same-origin' };
  if (body) config.body = JSON.stringify(body);

  const res = await fetch(`${API_BASE}${path}`, config);

  if (res.status === 401) {
    // force re-auth
    window.location.reload();
    return;
  }
  if (!res.ok) {
    const err = await res.json().catch(() => ({}));
    throw new Error(err.error || `API ${res.status}`);
  }
  return res.json();
}

export const customerApi = {
  list:   (token) => apiRequest('/customers', 'GET',    null, token),
  get:    (id, token) => apiRequest(`/customers/${id}`, 'GET', null, token),
  create: (data, token) => apiRequest('/customers', 'POST', data, token),
  update: (id, data, token) => apiRequest(`/customers/${id}`, 'PUT', data, token),
  delete: (id, token) => apiRequest(`/customers/${id}`, 'DELETE', null, token),
};
