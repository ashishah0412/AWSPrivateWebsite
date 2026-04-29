import React, { useState, useEffect, useCallback } from 'react';
import { useAuth } from '../auth/AuthProvider';
import { customerApi } from '../services/api';
import CustomerForm from './CustomerForm';

export default function CustomerList() {
  const { token } = useAuth();
  const [customers, setCustomers] = useState([]);
  const [editing, setEditing]     = useState(null);
  const [showForm, setShowForm]   = useState(false);
  const [error, setError]         = useState('');
  const [loading, setLoading]     = useState(true);

  const load = useCallback(async () => {
    try {
      setLoading(true);
      const data = await customerApi.list(token);
      setCustomers(data);
      setError('');
    } catch (e) { setError(e.message); }
    finally { setLoading(false); }
  }, [token]);

  useEffect(() => { load(); }, [load]);

  const handleCreate = async (data) => {
    try { await customerApi.create(data, token); setShowForm(false); load(); }
    catch (e) { setError(e.message); }
  };
  const handleUpdate = async (data) => {
    try { await customerApi.update(editing.customerId, data, token); setEditing(null); load(); }
    catch (e) { setError(e.message); }
  };
  const handleDelete = async (id) => {
    if (!window.confirm('Delete this customer?')) return;
    try { await customerApi.delete(id, token); load(); }
    catch (e) { setError(e.message); }
  };

  const thStyle  = { padding:12, textAlign:'left', fontWeight:600 };
  const tdStyle  = { padding:12 };
  const btnSmall = (bg) => ({ padding:'5px 14px', background:bg, color:'#fff', border:'none', borderRadius:4, cursor:'pointer', fontSize:'0.85rem' });

  return (
    <div style={{ padding:24, maxWidth:1000, margin:'0 auto' }}>
      {error && <div style={{ background:'#ffe0e0', color:'#c00', padding:12, borderRadius:4, marginBottom:16 }}>{error}</div>}

      <div style={{ display:'flex', justifyContent:'space-between', alignItems:'center', marginBottom:20 }}>
        <h2>Customers</h2>
        <button onClick={() => { setShowForm(true); setEditing(null); }}
          style={{ padding:'10px 22px', background:'#0f3460', color:'#fff', border:'none', borderRadius:4, cursor:'pointer', fontWeight:600 }}>
          + Add Customer
        </button>
      </div>

      {(showForm || editing) && (
        <CustomerForm
          customer={editing}
          onSubmit={editing ? handleUpdate : handleCreate}
          onCancel={() => { setShowForm(false); setEditing(null); }}
        />
      )}

      {loading ? (
        <p style={{ textAlign:'center', padding:40, color:'#888' }}>Loading…</p>
      ) : (
        <table style={{ width:'100%', borderCollapse:'collapse', background:'#fff', borderRadius:8, overflow:'hidden', boxShadow:'0 1px 4px rgba(0,0,0,.08)' }}>
          <thead>
            <tr style={{ background:'#1a1a2e', color:'#fff' }}>
              <th style={thStyle}>Name</th><th style={thStyle}>Email</th>
              <th style={thStyle}>Phone</th><th style={thStyle}>Company</th>
              <th style={{...thStyle, textAlign:'center'}}>Actions</th>
            </tr>
          </thead>
          <tbody>
            {customers.map(c => (
              <tr key={c.customerId} style={{ borderBottom:'1px solid #f0f0f0' }}>
                <td style={tdStyle}>{c.firstName} {c.lastName}</td>
                <td style={tdStyle}>{c.email}</td>
                <td style={tdStyle}>{c.phone}</td>
                <td style={tdStyle}>{c.company}</td>
                <td style={{...tdStyle, textAlign:'center', whiteSpace:'nowrap'}}>
                  <button onClick={() => setEditing(c)} style={btnSmall('#16213e')}>Edit</button>{' '}
                  <button onClick={() => handleDelete(c.customerId)} style={btnSmall('#e94560')}>Delete</button>
                </td>
              </tr>
            ))}
            {customers.length === 0 && (
              <tr><td colSpan={5} style={{ padding:32, textAlign:'center', color:'#999' }}>
                No customers yet — click <b>+ Add Customer</b> to create one.
              </td></tr>
            )}
          </tbody>
        </table>
      )}
    </div>
  );
}
