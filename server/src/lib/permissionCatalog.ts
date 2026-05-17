/**
 * Single source of truth for every permission key + the default role
 * presets created when a shop is onboarded.
 *
 * Anywhere you need the master list (seed, /platform/shops onboarding,
 * /permissions-catalog API), import from this module — DO NOT duplicate.
 */

export interface PermissionItem {
  key: string;
  label: string;
  hint?: string;
}
export interface PermissionGroup {
  group: string;
  items: PermissionItem[];
}

export const PERMISSION_CATALOG: PermissionGroup[] = [
  {
    group: 'Sales & Billing',
    items: [
      { key: 'invoice.create', label: 'Create invoices' },
      { key: 'invoice.view', label: 'View invoices' },
      { key: 'invoice.void', label: 'Void invoices' },
      { key: 'exchange.create', label: 'Create phone exchanges' },
      { key: 'exchange.view', label: 'View exchanges' },
      { key: 'return.create', label: 'Record sales returns / refunds' },
      { key: 'return.view', label: 'View sales returns' },
      { key: 'usedphone.view', label: 'View second-hand phone purchases' },
      { key: 'usedphone.create', label: 'Buy second-hand phones from customers' },
      { key: 'usedphone.pay', label: 'Pay sellers for second-hand phones' },
    ],
  },
  {
    group: 'Customers',
    items: [
      { key: 'customer.view', label: 'View customers' },
      { key: 'customer.create', label: 'Add customers' },
      { key: 'customer.edit', label: 'Edit customers' },
    ],
  },
  {
    group: 'Inventory',
    items: [
      { key: 'product.view', label: 'View products' },
      { key: 'product.create', label: 'Add products' },
      { key: 'product.edit', label: 'Edit products' },
      { key: 'product.delete', label: 'Delete products' },
      { key: 'stock.audit', label: 'Daily stock attendance' },
    ],
  },
  {
    group: 'Service & Repair',
    items: [
      { key: 'service.create', label: 'Create repair jobs' },
      { key: 'service.view', label: 'View repair jobs' },
      { key: 'service.edit', label: 'Update repair jobs' },
      { key: 'service.delete', label: 'Delete repair jobs' },
    ],
  },
  {
    group: 'Finance',
    items: [
      { key: 'expense.view', label: 'View expenses' },
      { key: 'expense.create', label: 'Record expenses' },
      { key: 'income.view', label: 'View income' },
      { key: 'income.create', label: 'Record income' },
      { key: 'supplier.view', label: 'View suppliers' },
      { key: 'supplier.manage', label: 'Manage suppliers & purchases' },
    ],
  },
  {
    group: 'Team',
    items: [
      { key: 'staff.manage', label: 'Manage staff' },
      { key: 'role.manage', label: 'Manage roles & permissions' },
      { key: 'attendance.self', label: 'Check in / check out' },
      { key: 'attendance.view_all', label: "See everyone's attendance" },
      { key: 'leave.request', label: 'Request leave' },
      { key: 'leave.approve', label: 'Approve / reject leave' },
    ],
  },
  {
    group: 'Insights',
    items: [
      { key: 'dashboard.view', label: 'View dashboard' },
      { key: 'reports.view', label: 'View reports' },
    ],
  },
  {
    group: 'Partners',
    items: [
      { key: 'partners.view', label: "View partner shops' stock" },
      { key: 'partners.manage', label: 'Manage partner network' },
    ],
  },
  {
    group: 'Shop settings',
    items: [
      { key: 'branch.manage', label: 'Manage branches' },
      { key: 'settings.manage', label: 'Edit shop info & logo' },
    ],
  },
];

/** Flat list of every permission key — used as the Owner default. */
export const ALL_PERMISSIONS: string[] = PERMISSION_CATALOG.flatMap((g) =>
  g.items.map((i) => i.key),
);

/**
 * Permissions intentionally NOT given to a Branch Manager.
 * A Branch Manager runs day-to-day operations at one branch but cannot:
 *   • change shop-wide settings (logo, GSTIN, print template)
 *   • create / delete branches
 *   • create / edit roles or change another role's permissions
 * They CAN still: manage their staff (hire / pay / disable), do everything
 * else billing-, inventory-, finance- and customer-related, run reports.
 */
const BRANCH_MANAGER_DENY = new Set<string>([
  'branch.manage',
  'role.manage',
  'settings.manage',
  'partners.manage', // approving partner network is shop-wide
]);

/** Default role: full operational control + shop-wide admin. */
export const OWNER_PERMISSIONS = [...ALL_PERMISSIONS];

/** Default role: full operational control, but no shop-wide admin. */
export const BRANCH_MANAGER_PERMISSIONS = ALL_PERMISSIONS.filter(
  (p) => !BRANCH_MANAGER_DENY.has(p),
);

/**
 * Default Cashier preset — narrow set for the till.
 * Used by the seed script and offered as a one-click preset in the UI.
 */
export const CASHIER_PERMISSIONS = [
  'dashboard.view',
  'invoice.create', 'invoice.view',
  'product.view',
  'customer.create', 'customer.edit', 'customer.view',
  'attendance.self',
  'leave.request',
  'service.create', 'service.view',
  'stock.audit',
  'partners.view',
  'return.create', 'return.view',
];
