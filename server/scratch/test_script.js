import fs from 'fs';

const API_BASE = 'http://localhost:4000';

async function loginUser(phone, password) {
  console.log(`\n--- Logging in with phone ${phone} ---`);
  const res = await fetch(`${API_BASE}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone, password })
  });
  const data = await res.json();
  if (!res.ok) {
    console.error(`Login failed for ${phone}:`, data);
    return null;
  }
  console.log(`Login successful for model: ${data.user.kind} - ${data.user.id}`);
  return data.accessToken;
}

async function requestAPI(path, token, method = 'GET', body = null) {
  const options = {
    method,
    headers: {
      'Authorization': `Bearer ${token}`
    }
  };
  if (body) {
    options.headers['Content-Type'] = 'application/json';
    options.body = JSON.stringify(body);
  }
  const res = await fetch(`${API_BASE}${path}`, options);
  const data = await res.json();
  return { status: res.status, data };
}

async function main() {
  // Scenario 1: Super Admin
  const adminToken = await loginUser('9999999999', 'admin123');
  if (adminToken) {
    console.log("Checking Admin Me Endpoint...");
    let meResult = await requestAPI('/me', adminToken);
    console.log("Admin /me status:", meResult.status);
  }

  // Scenario 2: Shop Owner
  const ownerToken = await loginUser('8888888888', 'owner123');
  let products = [];
  if (ownerToken) {
    const prodsResult = await requestAPI('/products', ownerToken);
    console.log("Owner /products status:", prodsResult.status);
    if (prodsResult.status === 200) {
       products = prodsResult.data.products;
       console.log(`Owner fetched ${products.length} products.`);
    }
  }

  // Scenario 3: Cashier
  const cashierToken = await loginUser('7777777777', 'cashier123');
  if (cashierToken) {
    // Try to view products
    const prodsResult = await requestAPI('/products', cashierToken);
    console.log("Cashier /products status:", prodsResult.status);

    if (products.length > 0) {
      const prod = products[0];
      console.log(`Attempting to create invoice for product: ${prod.id}`);
      
      const invoicePayload = {
        priceTier: 'RETAIL',
        lines: [
          {
            productId: prod.id,
            quantity: 1,
            unitPrice: Number(prod.priceRetail) || 100,
            discount: 0
          }
        ],
        paymentMode: 'CASH',
        amountPaid: Number(prod.priceRetail) || 100
      };

      const invResult = await requestAPI('/invoices', cashierToken, 'POST', invoicePayload);
      console.log("Invoice Creation result:", invResult.status);
      if (invResult.status !== 201) {
         console.error("Invoice Error:", JSON.stringify(invResult.data, null, 2));
      } else {
         console.log("Successfully created invoice for Cashier.");
         console.log("Invoice seqNum:", invResult.data.invoice.seqNumber);
      }
    }
  }
}

main().catch(console.error);
