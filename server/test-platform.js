// Quick smoke test for platform endpoints.
const BASE = 'http://localhost:4000';

async function run() {
  const login = await fetch(BASE + '/auth/login', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone: '9999999999', password: 'admin123' }),
  }).then((r) => r.json());
  const token = login.accessToken;
  console.log('1) Super admin logged in:', login.user.name);

  const stats = await fetch(BASE + '/platform/stats', {
    headers: { Authorization: `Bearer ${token}` },
  }).then((r) => r.json());
  console.log('2) /platform/stats:', JSON.stringify(stats.counts));
  console.log('   recent shops:', stats.recentShops.length);

  const shops = await fetch(BASE + '/platform/shops', {
    headers: { Authorization: `Bearer ${token}` },
  }).then((r) => r.json());
  console.log('3) /platform/shops count:', shops.shops.length);

  const onboard = await fetch(BASE + '/platform/shops', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({
      shopName: 'Test Mobiles',
      city: 'Thrissur',
      pincode: '680001',
      branchName: 'Main',
      branchCode: 'TSR01',
      ownerName: 'Test Owner',
      ownerPhone: '6666666666',
      ownerEmail: 'test@test.com',
      ownerPassword: 'test1234',
    }),
  });
  const onboardData = await onboard.json();
  console.log('4) Onboard:', onboard.status, onboardData.shop?.name ?? onboardData);

  // Login as the new owner
  const newLogin = await fetch(BASE + '/auth/login', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone: '6666666666', password: 'test1234' }),
  }).then((r) => r.json());
  console.log('5) New owner logged in:', newLogin.user?.name, '| role:', newLogin.user?.role?.name);
}

run().catch(console.error);
