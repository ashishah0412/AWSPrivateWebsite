import React, { createContext, useContext, useState, useEffect, useCallback } from 'react';

const AuthContext = createContext(null);

/*
 * AUTH_MODE is injected at build time via .env:
 *   REACT_APP_AUTH_MODE = "cognito"  → Option A
 *   REACT_APP_AUTH_MODE = "alb"      → Option B
 */
const AUTH_MODE       = process.env.REACT_APP_AUTH_MODE || 'cognito';
const COGNITO_DOMAIN  = process.env.REACT_APP_COGNITO_DOMAIN || '';
const CLIENT_ID       = process.env.REACT_APP_COGNITO_CLIENT_ID || '';
const REDIRECT_URI    = process.env.REACT_APP_COGNITO_REDIRECT_URI || '';
const LOGOUT_URI      = process.env.REACT_APP_COGNITO_LOGOUT_URI || '';
const ENTRA_TENANT_ID = process.env.REACT_APP_ENTRA_TENANT_ID || '';

export function AuthProvider({ children }) {
  const [user, setUser]       = useState(null);
  const [token, setToken]     = useState(null);
  const [loading, setLoading] = useState(true);

  // -----------------------------------------------------------------------
  // Option A helpers (Cognito)
  // -----------------------------------------------------------------------
  const cognitoLogin = () => {
    window.location.href =
      `https://${COGNITO_DOMAIN}/oauth2/authorize?` +
      `client_id=${CLIENT_ID}&response_type=code&scope=openid+profile+email&` +
      `redirect_uri=${encodeURIComponent(REDIRECT_URI)}&identity_provider=AzureEntraID`;
  };

  const cognitoLogout = () => {
    setUser(null); setToken(null);
    sessionStorage.removeItem('id_token');
    sessionStorage.removeItem('access_token');
    window.location.href =
      `https://${COGNITO_DOMAIN}/logout?client_id=${CLIENT_ID}&logout_uri=${encodeURIComponent(LOGOUT_URI)}`;
  };

  const handleCognitoCallback = useCallback(async (code) => {
    try {
      console.log('🔐 Exchanging auth code via backend...', { code: code.substring(0, 10) + '...' });
      
      // Call backend Lambda to exchange code for tokens
      // The backend has the client secret and securely exchanges with Cognito
      const res = await fetch(`${process.env.REACT_APP_API_BASE_URL}/auth/token`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ code })
      });
      
      const data = await res.json();
      console.log('📡 Token response:', { status: res.status, hasIdToken: !!data.id_token, hasAccessToken: !!data.access_token, error: data.error });
      
      if (data.error) {
        console.error('❌ Token exchange failed:', data.error_description || data.error);
        return;
      }
      
      if (data.id_token) {
        sessionStorage.setItem('id_token', data.id_token);
        sessionStorage.setItem('access_token', data.access_token);
        const payload = JSON.parse(atob(data.id_token.split('.')[1]));
        console.log('✅ User authenticated:', { email: payload.email, name: payload.name });
        setUser({ email: payload.email, name: payload.name || payload.email });
        setToken(data.access_token);
      } else {
        console.error('❌ No id_token in response:', data);
      }
    } catch (e) { 
      console.error('❌ Token exchange failed with exception:', e); 
    }
  }, []);

  // -----------------------------------------------------------------------
  // Option B helpers (ALB native OIDC — session-cookie based)
  // -----------------------------------------------------------------------
  const albLogin  = () => { window.location.reload(); }; // ALB redirects automatically
  const albLogout = () => {
    setUser(null); setToken(null);
    window.location.href =
      `https://login.microsoftonline.com/${ENTRA_TENANT_ID}/oauth2/v2.0/logout` +
      `?post_logout_redirect_uri=${encodeURIComponent(window.location.origin)}`;
  };

  // -----------------------------------------------------------------------
  // Initialisation
  // -----------------------------------------------------------------------
  useEffect(() => {
    if (AUTH_MODE === 'alb') {
      // ALB mode — fetch /api/me (cookie is sent automatically)
      fetch('/api/me', { credentials: 'same-origin' })
        .then(r => { if (r.ok) return r.json(); throw new Error('unauth'); })
        .then(d => { setUser(d); setLoading(false); })
        .catch(() => setLoading(false));
      return;
    }

    // Cognito mode — check session storage first
    const stored = sessionStorage.getItem('id_token');
    const storedAccess = sessionStorage.getItem('access_token');
    if (stored) {
      try {
        const p = JSON.parse(atob(stored.split('.')[1]));
        if (p.exp * 1000 > Date.now()) {
          setUser({ email: p.email, name: p.name || p.email });
          setToken(storedAccess);
        } else {
          sessionStorage.removeItem('id_token');
          sessionStorage.removeItem('access_token');
        }
      } catch (_) { /* bad token */ }
    }

    // Handle ?code= callback
    const code = new URLSearchParams(window.location.search).get('code');
    console.log('🔍 Checking for auth callback...', { url: window.location.href, code: code ? 'present' : 'missing' });
    if (code) {
      console.log('📌 Processing auth callback with code');
      handleCognitoCallback(code).then(() => {
        window.history.replaceState({}, '', window.location.pathname);
        setLoading(false);
      });
    } else {
      setLoading(false);
    }
  }, [handleCognitoCallback]);

  // -----------------------------------------------------------------------
  // Public API
  // -----------------------------------------------------------------------
  const login  = AUTH_MODE === 'alb' ? albLogin  : cognitoLogin;
  const logout = AUTH_MODE === 'alb' ? albLogout : cognitoLogout;

  return (
    <AuthContext.Provider value={{ user, token, login, logout, loading, authMode: AUTH_MODE }}>
      {children}
    </AuthContext.Provider>
  );
}

export const useAuth = () => useContext(AuthContext);
