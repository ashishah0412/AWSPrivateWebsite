import React from 'react';

function App() {
  // Note: In a real app, you'd fetch user data from a 
  // private Lambda API that reads ALB headers.
  return (
    <div style={{ padding: '40px', fontFamily: 'sans-serif', textAlign: 'center' }}>
      <header style={{ borderBottom: '2px solid #ff9900', paddingBottom: '20px' }}>
        <h1>Internal Secure Portal</h1>
        <p>Authentication: <strong>Microsoft Entra ID via Amazon Cognito</strong></p>
      </header>
      
      <main style={{ marginTop: '30px' }}>
        <div style={{ background: '#f4f4f4', padding: '20px', borderRadius: '8px', display: 'inline-block' }}>
          <h3>Welcome!</h3>
          <p>You have successfully authenticated through the Internal ALB.</p>
          <p>Your session is secured by AWS PrivateLink.</p>
        </div>
      </main>

      <footer style={{ marginTop: '50px' }}>
        {/* Replace <domain> with your Cognito Domain */}
        <a href="https://<your-cognito-domain>.auth.us-east-1.amazoncognito.com/logout?client_id=<your-client-id>&logout_uri=https://myinternalprivatewebsite.local" 
           style={{ color: '#d13212', textDecoration: 'none', fontWeight: 'bold' }}>
          Logout from Session
        </a>
      </footer>
    </div>
  );
}

export default App;