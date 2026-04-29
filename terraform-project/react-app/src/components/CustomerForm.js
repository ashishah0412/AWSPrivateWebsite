import React, { useState, useEffect } from 'react';

const inputStyle = { padding:10, borderRadius:4, border:'1px solid #ccc', fontSize:'0.95rem', width:'100%' };

export default function CustomerForm({ customer, onSubmit, onCancel }) {
  const [form, setForm] = useState({ firstName:'', lastName:'', email:'', phone:'', company:'' });

  useEffect(() => { if (customer) setForm(customer); }, [customer]);

  const handle = e => setForm({ ...form, [e.target.name]: e.target.value });

  return (
    <div style={{ padding:24, background:'#fff', borderRadius:8, marginBottom:24, boxShadow:'0 1px 4px rgba(0,0,0,.1)' }}>
      <h3 style={{ marginBottom:16 }}>{customer ? 'Edit Customer' : 'Add New Customer'}</h3>
      <div style={{ display:'grid', gridTemplateColumns:'1fr 1fr', gap:12 }}>
        <input name="firstName" placeholder="First Name *" value={form.firstName} onChange={handle} required style={inputStyle} />
        <input name="lastName"  placeholder="Last Name *"  value={form.lastName}  onChange={handle} required style={inputStyle} />
        <input name="email" type="email" placeholder="Email *" value={form.email} onChange={handle} required style={inputStyle} />
        <input name="phone" placeholder="Phone" value={form.phone} onChange={handle} style={inputStyle} />
        <input name="company" placeholder="Company" value={form.company} onChange={handle} style={{ ...inputStyle, gridColumn:'span 2' }} />
        <div style={{ gridColumn:'span 2', display:'flex', gap:8, marginTop:4 }}>
          <button onClick={() => onSubmit(form)}
            style={{ padding:'10px 28px', background:'#0f3460', color:'#fff', border:'none', borderRadius:4, cursor:'pointer', fontWeight:600 }}>
            {customer ? 'Update' : 'Create'}
          </button>
          <button onClick={onCancel}
            style={{ padding:'10px 28px', background:'#e0e0e0', border:'none', borderRadius:4, cursor:'pointer' }}>
            Cancel
          </button>
        </div>
      </div>
    </div>
  );
}
