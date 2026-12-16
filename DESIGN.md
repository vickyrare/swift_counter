# SwiftCounter product design

SwiftCounter is a multi-vendor point-of-sale system for businesses that sell goods or services. The first product surface is a Flutter app for vendor owners and cashiers. A web app follows with a platform admin console and a vendor workspace backed by the same sales and catalog data.

## First release

- Sign in, select a business if the account has access to several, and open Sell.
- Create categories and items with a name, price, availability, optional image, and a tax setting. Support optional stock tracking for goods and let services be sold without stock tracking.
- Find items by name or category, tap to add them, adjust quantities, review totals, record payment, and print a thermal receipt.
- Continue selling and printing during internet outages on previously set-up devices. Sync saved sales automatically when internet access returns.
- Look up completed sales and reprint receipts. Give owners access to staff, business settings, and sales summaries.
- Keep barcode scanning and scanner integration outside the first release. Treat variants, weighed quantities, advanced inventory, and customer self-checkout as later design work.

## Roles and business access

| Role | Access |
| --- | --- |
| Vendor owner | Manage the business profile, catalog, staff access, tax and receipt settings, and view business sales and reports. |
| Vendor staff | Create sales, print receipts, and look up or reprint receipts within the assigned business and permissions. |
| Platform admin | Monitor vendors and sales across the platform, manage vendor status and platform access, and review audit activity. |

Business membership determines vendor access. The app displays the active business in the header and protects a draft cart when switching businesses. The backend verifies membership and permissions for every business-scoped operation. Keep platform admin access separately assigned and audit cross-vendor detail access and administrative changes.

## Flutter app

| Screen | Design |
| --- | --- |
| Sign in and business selection | Open Sell directly for a single business. Show a business picker when the account has multiple memberships. |
| Sell | On landscape tablets, show searchable item tiles beside a persistent cart. On phones, show the catalog with a pinned cart button displaying item count and total. Both layouts use category filters, large touch targets, and visible item prices. Show offline status and the number of sales awaiting sync. |
| Cart and payment | Show quantities, line totals, discounts if enabled, tax, and the final amount. Customer name and notes are optional. For cash, enter tendered amount and show change due. For externally processed card payments, record payment after the cashier confirms it. |
| Sale complete | Show the receipt number, amount paid, and actions to print or start a new sale. Show the print outcome independently of sale completion. |
| Catalog | Add, edit, and archive items and manage categories. Keep unavailable items visible with a clear status and disable tap-to-add. |
| Sales | Find a transaction by receipt number, date, or payment method. Open and reprint locally saved receipts while offline. Show whether each local sale is pending sync, synced, or needs attention. |
| Reports and settings | Show sales summaries by date and payment method. Configure business details, currency, taxes, staff access, and receipt printers according to role. |

Use warm off-white surfaces, charcoal text, and blue for primary actions. Give item names and prices a clear hierarchy, with optional product photos. Use text alongside color for printer, item availability, and payment status.

## Checkout and thermal receipts

1. The cashier reviews the total and confirms payment. Use a versioned catalog and tax snapshot downloaded for the active business. When connected, refresh stale pricing before payment confirmation and ask the cashier to review any change. While offline, use the last synced snapshot.
2. Save the sale and its sync entry together on the device before showing completion, whether online or offline. Keep the same sale ID across restarts and retries. Save item names, quantities, unit prices, and tax and discount amounts with the sale so later catalog edits leave historical receipts accurate.
3. Print from the saved sale. Include business details, receipt number, local date and time, line items, subtotal, discounts and tax when applicable, total, payment method, cash tendered and change when applicable, and an optional footer.
4. If printing fails, keep the sale complete. Let the cashier retry, choose another configured printer, or start a new sale and reprint from Sales later. Track each print attempt against the receipt. Use “Sent to printer” when the connection can confirm delivery only, and reserve “Printed” for devices that can confirm it.

Printer settings should support connecting, naming, selecting paper width, and running a test print. Show the selected printer and connection status at checkout. The initial hardware list is an open decision. Validate the chosen printer models, connection types, paper widths, and mobile operating systems before committing to support.

## Offline operation and sync

- **Set up while online.** Initial sign-in and business setup download the device registration, business permissions, catalog, tax rules, and receipt settings. During an outage, an authorized cashier on that device can search the cached catalog, complete sales, and print or reprint using a configured printer reachable over a local connection. Cash and externally confirmed payments can be recorded offline. Payment integrations that require a connection stay unavailable during the outage.
- **Keep each sale recoverable.** Protect local business data and persist the sale and pending upload in one transaction, including the cashier, device, local sale time, pricing snapshot version, and payment details. Use a receipt number with a business-unique device prefix and a locally persisted sequence so two offline devices can issue different receipt numbers. Keep the printed number after sync. Retain pending records across app restarts and sign-out, scoped to the originating business. Make pending work visible before a device is removed or its local data is cleared.
- **Sync automatically.** Retry pending uploads when the service becomes reachable while the app is active, and resume on app launch. The server checks tenant access, device identity, and the original catalog and tax versions, then independently verifies totals against those versions. It deduplicates by business and sale ID so a lost acknowledgement cannot double-count sales or stock movements. Keep retryable failures queued and surface mismatches or access changes for review while preserving the original sale and receipt. Sync print attempts separately once the server accepts the sale.
- **Reconcile across devices.** An offline device can show stock based on its last sync and its own recorded sales. Other devices may sell the same stock during the outage. Apply each accepted stock movement once on sync and flag shortages for the vendor to reconcile. Use the recorded sale time for business-day reporting and retain the server sync time separately.
- **Show the limits of platform visibility.** Vendor web reports and the admin console include sales after devices sync. Show each device’s last successful sync so owners and admins can interpret delays. Apply membership or vendor status changes when the device reconnects. Define how long cached permissions can authorize offline sales as part of launch policy.

## Web app and platform admin

- **Overview** shows active vendors, transaction counts, sales totals by currency, and operational alerts. Report printer issues from recorded attempts and show the last reported time.
- **Vendors** provides searchable business profiles, status, staff counts, and recent activity. Authorized admins can activate or suspend a business with a recorded reason.
- **Sales monitor** lets authorized admins filter across businesses by date, receipt number, and payment method. The details view shows the sale, payment state, and print attempt history.
- **Users and audit log** manage platform roles and record who changed vendor status or permissions and when.
- **Vendor workspace** provides browser access to the vendor's own catalog, sales history, reports, and settings as the web product expands.

## Core records

| Record | Design |
| --- | --- |
| Business and membership | Business profile, currency, time zone, settings, and status. Membership connects a user to a business with an explicit role. |
| Category and catalog item | Business-scoped identity, name, category, price, availability, and optional image and stock. Use the currency’s minor units for money. |
| Sale and pending sync entry | Stable sale ID, business ID, cashier and device IDs, customer-facing receipt number, sale and sync times, currency, catalog and tax versions, item and total snapshots, payment details, and local sync state. |
| Printer and print attempt | Business-scoped printer configuration and an attempt linked to a sale, with time, outcome, and error details when available. |
| Audit event | Actor, action, target, timestamp, and reason when applicable. |

## What to carry forward from Food On The Go

| Existing reference | SwiftCounter adaptation |
| --- | --- |
| [Flutter counter POS](../food-truck/mobile/lib/src/screens/owner_pos_screen.dart) | Reuse the tap-to-add, quantity adjustment, optional notes, and checkout feedback patterns. Make the flow accessible directly after sign-in. |
| [Web POS](../food-truck/src/components/OwnerPosManager.tsx) | Use the searchable product grid and persistent cart as the tablet layout reference. |
| [Catalog model](../food-truck/mobile/lib/src/models/food_place.dart) | Carry forward item identity, price, category, image, and availability. Adapt the model for a general catalog with optional stock. |
| [Flutter order repository](../food-truck/mobile/lib/src/repositories/order_repository.dart) and [checkout transaction](../food-truck/functions/index.js#L3381) | Carry forward trusted pricing and duplicate-sale prevention. Adapt checkout for versioned catalog snapshots, durable local sales, and tenant-scoped sync. Replace the owner-account-to-business mapping with explicit business memberships. |
| [Existing POS scope](../food-truck/README.md#owner-pos-interface-design) | The reference provides order confirmation and pickup codes. SwiftCounter needs customer-facing receipt numbers and a new thermal-print workflow. Kitchen queues, pickup timing, food-specific fulfilment, and PayID-specific behavior stay with the reference product. |

## Open design decisions

- Initial printer models, connection types, paper widths, and supported mobile operating systems.
- How long a device may operate under cached permissions and who reviews sync exceptions when access or pricing records cannot be verified.
- Launch payment methods, whether any require direct payment integration, and when to introduce refunds and voids.
- Whether vendor onboarding starts with admin setup or self-service registration.

## Design review and pilot readiness

The Flutter design is ready for wireframes. The vendor can find items by search or category, record a sale, and print a receipt. Previously set-up devices support the same counter workflow during an internet outage. Business-scoped sales records support both vendor reporting and the later web admin console.

| Priority | Decision | Proposed direction |
| --- | --- | --- |
| High | Vendor setup before the web admin console ships | Define how the first vendors, owner accounts, and devices are provisioned. Decide what platform operators need to see or manage during the Flutter pilot. |
| High | Offline behavior outside the sales flow | Use cached catalog data for selling. Keep catalog and staff changes online. Show when reports were last refreshed and whether local sales are awaiting sync. |
| High | Initial printer support | Choose an initial mobile device, printer model, connection type, and paper width. Verify sale, print, and reprint with internet access disabled before expanding hardware support. |
| Medium | Corrections to completed sales | Define how pilot vendors correct an incorrect payment method or finalized sale, who authorizes the correction, and how it appears in reports. Full refund and void workflows can follow later. |

Before the pilot takes real payments, verify thermal printing and reprinting on the chosen hardware during an outage, and pass the end-to-end interrupted checkout and sync recovery scenario below.

## Corner cases for later review

The following cases are deferred. The proposed handling is a starting point for a later design review.

| Priority | Corner case | Proposed handling |
| --- | --- | --- |
| High | The cashier accepts cash or an external terminal approves a payment, then the app closes or runs out of storage before saving the sale. | Save a checkout draft before accepting payment. On reopen, let the cashier verify the payment outcome and finish the same sale without charging again. |
| High | A cashier loses access, the device is retired, or the vendor is suspended before queued offline sales sync. | Enforce access changes on reconnect and define how an authorized owner or admin can reconcile completed sales while preserving the original cashier and receipt. |
| High | A queued sale uses a price or tax rule that changed during the outage, or an item was archived. | Retain historical catalog and tax versions for the supported offline period. Use consistent rounding and discount rules on the device and server. Preserve the original receipt and surface any verification failure for review. |
| High | A device is lost or wiped before syncing, or a restored backup rolls back its receipt sequence. | Show unsynced sales before sign-out, device retirement, or clearing local data. Define recovery expectations for a lost device and issue a fresh receipt prefix when a reset or restored device is re-enrolled. |
| Medium | A printer acknowledgement is lost, or the printer runs out of paper partway through a receipt. | Show when the print outcome is unknown. Make reprinting deliberate, preserve the receipt number, and mark the reprint as a copy. |
| Medium | The device clock is wrong, or a sale syncs after the business day closes. | Use the business time zone for reporting, flag implausible device times, and decide how late sales affect closed reports. |
| Medium | Two offline devices sell the last unit, or a cashier opens a cart left under another business or cashier account. | Define when tracked stock can be oversold and who resolves shortages. Scope drafts, cached receipts, and printer selection to the active business and require an explicit handoff when the cashier changes. |

### End-to-end recovery scenario

Record a payment offline and interrupt checkout before the sale is saved. Reopen the app, recover the checkout without taking a second payment, and print the receipt. Reconnect, simulate a lost sync acknowledgement, and let the retry complete. Verify that the system records one sale, one receipt number, and one stock movement for the tracked item, with the original receipt available for reprint.
