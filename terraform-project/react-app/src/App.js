import React from 'react';
import { AuthProvider, useAuth } from './auth/AuthProvider';
import Navbar from './components/Navbar';
import CustomerList from './components/CustomerList';

function AppContent() {
  const { user, loading, authMode } = useAuth();

  if (loading) return <div style={{ padding:60, textAlign:'center', color:'#666' }}>Authenticating…</div>;

  return (
    <div style={{ minHeight:'100vh', background:'#f0f2f5' }}>
      <Navbar />
      {user ? (
        <CustomerList />
      ) : (
        <div style={{ padding:60, textAlign:'center' }}>
          <h1 style={{ marginBottom:12 }}>Customer Management System</h1>
          <p style={{ color:'#666', marginBottom:24 }}>
            {authMode === 'alb'
              ? 'You will be redirected to Azure AD for authentication…'
              : 'Please log in with your Azure AD credentials to continue.'}
          </p>
        </div>
      )}
    </div>
  );
}

export default function App() {
  return (
    <AuthProvider>
      <AppContent />
    </AuthProvider>
  );
}
