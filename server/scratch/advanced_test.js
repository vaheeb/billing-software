import fs from 'fs';

const API_BASE = 'http://localhost:4000';

async function loginUser(phone, password) {
  const res = await fetch(`${API_BASE}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone, password })
  });
  const data = await res.json();
  if (!res.ok) return { success: false, status: res.status, data };
  return { success: true, token: data.accessToken, user: data.user };
}

async function requestAPI(path, token, method = 'GET', body = null) {
  const options = {
    method,
    headers: { 'Authorization': `Bearer ${token}` }
  };
  if (body) {
    options.headers['Content-Type'] = 'application/json';
    options.body = JSON.stringify(body);
  }
  const res = await fetch(`${API_BASE}${path}`, options);
  const data = await res.json();
  return { status: res.status, data };
}

async function runTests() {
  console.log("=== STARTING FULL APPLICATION TESTS ===");
  const owner = await loginUser('8888888888', 'owner123');
  const cashier = await loginUser('7777777777', 'cashier123');

  if (!owner.success || !cashier.success) {
     console.error("Critical: Cannot login");
     return;
  }
  let ownerToken = owner.token;
  let cashierToken = cashier.token;

  console.log("\n[TEST] 1. Shop Owner Creates Customer");
  let cust = await requestAPI('/customers', ownerToken, 'POST', {
     name: 'John Doe',
     phone: '5551234567'
  });
  console.log("Create Customer:", cust.status, cust.data.error || "OK");

  console.log("\n[TEST] 2. Cashier Creates Product (Should it be allowed?)");
  let prodAttempt = await requestAPI('/products', cashierToken, 'POST', {
     name: 'Cashier iPhone',
     category: 'Phone',
     sku: 'CSH-IPHONE',
     priceRetail: 1000,
     taxRatePct: 18,
     isSerialized: true
  });
  console.log("Cashier creating product:", prodAttempt.status, prodAttempt.data.error || "OK");

  console.log("\n[TEST] 3. Shop Owner Creates Product");
  let ownerProd = await requestAPI('/products', ownerToken, 'POST', {
     name: 'Test Charger',
     category: 'Accessory',
     sku: 'TST-CHG-01',
     priceRetail: 50,
     taxRatePct: 18,
     isSerialized: false,
     warrantyMonths: 12
  });
  console.log("Owner creating product:", ownerProd.status, ownerProd.data.error || "OK");
  
  if (ownerProd.status === 201) {
      console.log("\n[TEST] 4. Shop Owner Adds Stock (Branch Stock)");
      // Note: we might need to know branch ID, but let's try an API like stockAudit or intake
      // Wait, there might be a route to manually add stock?
  }

  console.log("\n[TEST] 5. Cashier creates Invoice for existing product");
  let prods = await requestAPI('/products', cashierToken);
  let availableProd = prods.data.products.find(p => !p.isSerialized);
  if (availableProd) {
      let invResult = await requestAPI('/invoices', cashierToken, 'POST', {
        priceTier: 'RETAIL',
        lines: [
          {
            productId: availableProd.id,
            quantity: 2,
            unitPrice: availableProd.priceRetail,
            discount: 0
          }
        ],
        amountPaid: availableProd.priceRetail * 2
      });
      console.log("Invoice creation:", invResult.status, invResult.data.error || "OK");
  } else {
      console.log("No non-serialized products to test invoice generation");
  }

  console.log("\n[TEST] 6. View Leaves (Cashier viewing own, Owner viewing all)");
  let cashierLeaves = await requestAPI('/leaves', cashierToken);
  console.log("Cashier Leaves:", cashierLeaves.status, cashierLeaves.data.error || "OK");

  console.log("\n[TEST] 7. Reports check (Owner)");
  let reports = await requestAPI('/reports/dashboard-summary', ownerToken);
  console.log("Owner Dashboard Summary:", reports.status, reports.data.error || "OK");

  console.log("=== TESTS COMPLETE ===");
}

runTests().catch(console.error);
