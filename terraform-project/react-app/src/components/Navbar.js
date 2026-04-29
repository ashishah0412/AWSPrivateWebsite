import React from 'react';
import { useAuth } from '../auth/AuthProvider';

const styles = {
  nav:  { display:'flex', justifyContent:'space-between', alignItems:'center', padding:'14px 24px', background:'#1a1a2e', color:'#fff' },
  h2:   { margin:0, fontSize:'1.2rem' },
  info: { display:'flex', alignItems:'center', gap:16 },
  user: { fontSize:'0.9rem', opacity:0.85 },
  btn:  { padding:'8px 18px', border:'none', borderRadius:4, cursor:'pointer', fontWeight:600 },
};

export default function Navbar() {
  const { user, login, logout } = useAuth();
  return (
    <nav style={styles.nav}>
      <h2 style={styles.h2}>Customer Management</h2>
      <div style={styles.info}>
        {user ? (
          <>
            <span style={styles.user}>Welcome, {user.name || user.email}</span>
            <button onClick={logout} style={{...styles.btn, background:'#e94560', color:'#fff'}}>Logout</button>
          </>
        ) : (
          <button onClick={login} style={{...styles.btn, background:'#0f3460', color:'#fff'}}>Login with Azure AD</button>
        )}
      </div>
    </nav>
  );
}
