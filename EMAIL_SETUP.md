# Waypoint — automatic expense emails (Firebase Spark + Resend)

## What it does
- New expenses are saved to Firestore first, with an immutable creator UID and server creation timestamp.
- If a new expense has unpaid budget-only participants, the Flutter app calls the Worker automatically. No mail app opens and there is no extra Send button.
- The Worker accepts only tripId and expenseId, authenticates using the Firebase ID token via Firestore REST, checks current expense-write permission and creator, then computes recipient addresses and equal shares from the stored documents. Linked Waypoint accounts use existing in-app notifications instead.
- It sends a separate private email to each eligible debtor using Resend's batch endpoint. Sender is Waypoint's verified address; Reply-To is the verified email of the expense creator. The text names the actual payer and shows exact cent-rounded shares. No notes, private profile data, or other participants' email addresses are sent.
- A small D1 ledger and Resend idempotency prevent repeat submission of the same expense. The ledger stores hashes, counts, timestamps and state, not message bodies or recipient addresses. Limits: 20 recipients per expense, 20 per creator and trip owner per UTC day, 100 total per day, at most 3 attempts within 23 hours of creation. This is an intentional anti-abuse limit, not a Resend pricing claim.
- Email/password users must verify their Waypoint email once. Google verified accounts normally already meet this requirement. If needed the app offers a Verify email action, and Expense options → Expense email status / retry lets the creator retry recent expenses. Existing accepted emails are not submitted again.
- An email failure never rolls back or duplicates the expense. Resend acceptance is not a guarantee of delivery to the inbox. Check the Resend dashboard for delivery, bounce or complaint status. There is no background queue/guaranteed retry if the app closes before reaching the Worker. Edits and deletions do not send further emails or reminders. Existing expenses without the creator field are not backfilled or mailed.
- Only add external participants who agree to receive expense updates. Their addresses and expense details are transmitted to Resend, a third-party email provider.

## 1. Resend
1. Create a free account: https://resend.com/signup
2. For real external recipients, verify a domain you own at https://resend.com/domains. Add the DNS records shown by Resend and wait for sending verification. Example: mail.yourdomain.com, then use Waypoint <expenses@mail.yourdomain.com>. Replace the example with your actual verified domain.
3. Create a Sending access API key at https://resend.com/api-keys. Restrict it to the sending domain when possible. Keep it private; never put it in Flutter, GitHub or chat.
4. For a test without your own domain, use Waypoint <onboarding@resend.dev> and your own Resend account email as the budget participant. This test sender cannot send arbitrary real recipients. A domain you own is required for production and registration may cost money.

## 2. Pull the code and publish rules
From the Flutter project root in PowerShell:

```powershell
git pull origin feature/trip-workspace-tabs
firebase deploy --only firestore:rules --project waypoint-app-aleks
```

The rules retain compatibility with legacy expenses but prevent new email-enabled expenses from forging the creator or changing the creation timestamp. No Firebase Blaze, Storage or Cloud Functions required.

## 3. Deploy the free Cloudflare Worker
Create a Cloudflare account at https://dash.cloudflare.com/ and ensure Workers & Pages is available. From project root:

```powershell
cd email-worker
npm install
npm test
npx wrangler login
npx wrangler d1 create waypoint-expense-mail
```

Copy the database ID from the command output into wrangler.toml in place of REPLACE_WITH_D1_DATABASE_ID. If the CLI offers to add a binding automatically, use DB and ensure exactly one D1 binding exists with that actual ID. Then:

```powershell
npx wrangler d1 migrations apply DB --remote
npx wrangler deploy
npx wrangler secret put RESEND_API_KEY
npx wrangler secret put EMAIL_FROM
```

Paste the Resend key only at the first secret prompt. At the second prompt enter your actual verified sender (for example Waypoint <expenses@mail.yourdomain.com>, or the test sender above). The Worker refuses sending if secrets are missing. Wrangler prints the public HTTPS Worker URL. Save it; its path must be /api/expense-email. Do not put secrets in the URL. The Firestore project ID is already configured in wrangler.toml as waypoint-app-aleks.

## 4. Run Flutter with the public endpoint
Return to the root and replace the URL with the actual URL printed by Wrangler:

```powershell
cd ..
flutter analyze
flutter test
flutter run --dart-define=EXPENSE_EMAIL_ENDPOINT=https://waypoint-expense-email.YOUR-SUBDOMAIN.workers.dev/api/expense-email
```

Keep your existing --dart-define=GEOAPIFY_API_KEY=... and any other launch defines on that same command, or set EXPENSE_EMAIL_ENDPOINT in your IDE run configuration. Stop and run again; a hot restart does not change compile-time defines. The endpoint is a public URL, not a secret. If omitted, the previous manual email composer is retained.

## 5. Test
Sign in with a verified Waypoint account. Add a consenting budget-only participant with a valid recipient email. Create a new expense of EUR 30, split equally between you and two other people, including the budget-only participant. Choose yourself as payer. Save: the app should show "Expense saved. 1 expense email(s) submitted." No external email application should open. Verify the email in the Resend dashboard and the recipient inbox. Try the same expense's status/retry menu; it should not submit a second email. Use a separate test trip; don't send test messages to real third parties without permission.

If sending is rejected, check the verified sender, API key and Resend logs. If a request is pending, wait at least 60 seconds before retrying. If the original expense or recipient data changed, the Worker refuses to retry a changed payload rather than risking a duplicate. The ledger is deliberately retained for deduplication.

## Free plan and limitations
Resend's Free plan currently allows 100 emails/day and 3,000/month. Cloudflare Worker and D1 free allowances are suitable for small development use; check current limits. Domain registration is separate. Keep the free plan selected, monitor usage, and do not enable paid overages. Firebase Spark remains unchanged. No real email is sent until the external services, secrets, domain and Flutter endpoint are configured.

Official references:
- https://resend.com/pricing
- https://developers.cloudflare.com/workers/tutorials/send-emails-with-resend/
- https://developers.cloudflare.com/d1/get-started/
- https://firebase.google.com/docs/firestore/use-rest-api
- https://resend.com/changelog/batch-idempotency-keys

## Troubleshooting: no request in Wrangler tail

Open the deployed Worker URL with /api/expense-email in a browser (GET). The endpoint returns {"code":"ready","configured":true} if its required bindings and secrets exist; this does not verify Resend credentials or DNS. Restart Flutter completely with the exact deployed HTTPS URL in EXPENSE_EMAIL_ENDPOINT. When creating a new expense, select an actual budget-only participant with a valid email as a split debtor (not the payer). The app now shows a preview of the number of eligible external recipients before saving and reports if no eligible recipient or no endpoint is configured. Flutter debug output and Wrangler tail show non-sensitive status codes. Do not share credentials, Firebase tokens, or private email addresses. With onboarding@resend.dev, the recipient must be the Resend signup address, distinct from the Waypoint owner or any accepted tripmate in that trip.
