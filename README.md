# DEVORA

Next.js 15 + Supabase digital-products marketplace.

## Setup
1. Configure `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, and a guardian-approved business WhatsApp contact.
2. Review and apply `supabase/migrations/202612300001_devora_marketplace.sql` to the intended Supabase project.
3. Deploy `supabase/functions/create-order-download`.
4. Assign admin only through trusted Supabase Auth `app_metadata.role=admin`, never user-editable metadata.
5. Run `npm run build` before deployment.

Payments are manual; there are no card payments, automatic verification, fake balances, or automatic payouts. A responsible adult must handle any payment-provider account, business contracts and payouts. Do not publish a minor's personal phone number; use a guardian-approved business contact.

All marketplace tables use RLS. Files are private and never executed. Service-role keys stay in Edge Function secrets and are never exposed to the browser. Only code and content the seller has rights to distribute may be listed.
