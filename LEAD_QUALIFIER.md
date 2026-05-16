# Lead Qualifier & Auto-Responder — n8n Workflow

## What it does (plain English)

When someone fills out a contact form on your website, a human normally has to read it, judge whether it's a real buyer or a tire-kicker, look up the company, and write a reply. That takes hours — sometimes days — and hot prospects go cold while they wait.

This workflow does the whole thing in **seconds**, automatically:

- **Reads every inbound lead** the moment it arrives at the webhook.
- **Acts as a virtual SDR** — Groq AI scores intent 1–10 and pulls out company size, role, industry, urgency, buying signals, and objections.
- **Files everything** — every lead (hot, warm, or cold) gets a row in Google Sheets so nothing is lost.
- **Replies instantly to the good ones** — if the AI scores ≥ 7, Gmail sends a personalized HTML email tailored to what the lead actually asked about.
- **Leaves the rest for you** — cold/warm leads are logged but not emailed, so you can follow up on your own terms.

The point: **hot prospects get a tailored reply while their interest is still warm**, and you stop losing deals to slow response time.

---

## One-line summary

Receives inbound leads via webhook, uses Groq AI to **score intent 1-10** and extract qualification data (company size, use case, urgency, role, industry, buying signals, objections), **logs every lead to Google Sheets**, and **auto-sends a personalized HTML reply via Gmail** when the score is ≥ 7.

Sales response time drops from hours to seconds.

---

## TL;DR — How it works, how to run it, what you need

### Active webhook (test mode)
```
https://fahad012.app.n8n.cloud/webhook-test/lead
```
This is the URL the test script posts to. It only fires after you click **"Listen for Test Event"** in the n8n editor. For production traffic from a real form, switch to the path `/webhook/lead` (same host, no `-test`) and activate the workflow.

### How the project works (data flow)
1. A form / script / integration POSTs a JSON lead to the webhook above.
2. **n8n** normalizes the payload (handles Typeform, custom JSON, common field aliases).
3. Invalid payloads (missing email, too-short message) return a 400-style JSON error.
4. Valid leads are sent to **Groq Llama 3.3 70B**, which returns a structured JSON qualification (intent score, urgency, buying signals, suggested reply, etc.).
5. Every lead — hot, warm, or cold — is appended as a row to **Google Sheets**.
6. If `intent_score >= 7`, n8n composes a personalized HTML email and sends it via **Gmail**.
7. The webhook responds to the caller with the full qualification JSON + `auto_replied` flag.

### How to run it (from scratch)
```powershell
# 1. cd into the project folder
cd "C:\Users\fahad\OneDrive\Desktop\Lead Qualifier"

# 2. In n8n: open the workflow, click "Listen for Test Event" on the Receive Lead node
#    (or toggle the workflow Active for the production URL).

# 3. Fire a test lead — the script targets the webhook above by default
.\test-lead.ps1 -Persona hot

# 4. Send the auto-reply to your own inbox instead of the demo address
.\test-lead.ps1 -Persona hot -Email "fa7793876@gmail.com"
```

### What scripts / files you need
| File | What it is | Required? |
|---|---|---|
| `lead-qualifier.json` | The n8n workflow definition (10 nodes). Import into n8n. | Yes |
| `test-lead.ps1` | PowerShell script that POSTs sample leads to the webhook. | Yes (for testing) |
| `output/` | Auto-created. Each run's response is saved as `lead_<persona>_<timestamp>.json`. | Auto |
| `LEAD_QUALIFIER.md` | This guide. | Reference |

### What you need to provide once (n8n side)
- **Groq Header Auth credential** (Bearer `gsk_...`) on the `Qualify with AI` node.
- **Gmail OAuth2 credential** on the `Send Reply Email` node.
- **Google Sheets OAuth2 credential** + Sheet ID on the `Log to Sheets` node (header row format below).
- **Sender constants** edited inside the `Draft Reply Email` node (name, title, company, calendar link).

### Minimum payload the webhook accepts
```json
{ "email": "jane@example.com", "message": "We need workflow automation for 200 employees..." }
```
`name`, `company`, `phone`, `role`, `source` are all optional. See **Webhook payload** below for the full list of accepted field aliases.

---

## What the AI returns for every lead

```json
{
  "intent_score": 9,
  "score_reasoning": "Explicit budget, urgent timeline, asking for technical demo. VP-level decision-maker.",
  "lead_quality": "hot",
  "estimated_company_size": "51-200",
  "use_case": "Replace Zapier for high-volume workflow automation",
  "urgency": "high",
  "role_inferred": "VP Engineering",
  "industry_inferred": "SaaS",
  "buying_signals": ["budget approved", "3-week decision timeline", "team of 4 engineers"],
  "objections_or_concerns": ["rate limits at high volume", "SOC 2 compliance"],
  "recommended_response_tone": "consultative",
  "suggested_subject_line": "Re: Workflow automation evaluation - happy to set up technical demo",
  "key_talking_points": [
    "We handle 10M+ executions per day with sub-second latency",
    "SOC 2 Type II certified, audit report available on request",
    "Self-hosted option available for security-sensitive workloads",
    "Custom Python nodes are first-class - we can show you live"
  ],
  "next_step_recommendation": "demo",
  "personalized_opening": "Thanks for reaching out, Jordan. Replacing Zapier at SaaS-volume is exactly what we're built for."
}
```

---

## Architecture (10 nodes)

```
Receive Lead          (Webhook POST /lead)
        |
Normalize Input       (Code - supports custom JSON + Typeform)
        |
Is Valid?             (IF - email + min message length)
   |-- valid -------> Qualify with AI       (HTTP -> Groq Llama 3.3 70B)
   |                       |
   |                  Parse AI Output       (Code - clamps to allowed enums)
   |                       |
   |                  Log to Sheets         (Google Sheets - appends a row)
   |                       |
   |                  Is Hot Lead?          (IF - intent_score >= 7)
   |                  |-- hot -> Draft Reply -> Send Reply -> Respond
   |                  '-- cold ------------------------------> Respond
   |
   '-- invalid -----> Return Validation Error
```

---

## Setup checklist

You need:
- [x] **Groq Header Auth credential** — already exists (reused from meeting-notes workflow)
- [x] **Gmail OAuth2 credential** — already exists (reused from meeting-notes workflow)
- [ ] **Google Sheet** — create one with specific column headers (see below)
- [ ] **Google Sheets OAuth2 credential** in n8n
- [ ] **Edit the sender details** in the `Draft Reply Email` node

---

## Step 1 — Create the Google Sheet

1. Go to https://sheets.google.com → **+ Blank**.
2. Rename the sheet (top left) to something like `Inbound Leads`.
3. Rename the first tab (bottom left, double-click `Sheet1`) to **`Leads`**.
4. Paste this header row into row 1 (copy and paste — it'll auto-split into columns):

```
Timestamp	Source	Name	Email	Company	Phone	Message	Intent Score	Lead Quality	Use Case	Urgency	Company Size	Role	Industry	Buying Signals	Concerns	Next Step	Auto-Replied	Score Reasoning
```

5. Make the header row bold (optional — `Ctrl+B`).
6. **Copy the Sheet ID** from the URL:
   ```
   https://docs.google.com/spreadsheets/d/THIS_LONG_STRING_HERE/edit
                                          ^^^^^^^^^^^^^^^^^^^^^^^
   ```
   Save it — you'll paste it into n8n in Step 4.

---

## Step 2 — Create the Google Sheets credential in n8n

### On n8n Cloud
1. **Credentials → + Add credential → Google Sheets OAuth2 API → Continue**.
2. Click **"Sign in with Google"**.
3. Pick your Google account (the same one that owns the sheet) → **Allow**.
4. Window closes → green ✅ → **Save**.
5. (Optional) Rename to `Google Sheets OAuth2` on the Details tab.

### On self-hosted n8n
Same Google Cloud setup as Gmail, but also enable the **Google Sheets API** in the Library, and add scope `https://www.googleapis.com/auth/spreadsheets`.

---

## Step 3 — Import the workflow

1. n8n → **Workflows → Import from File**.
2. Select `lead-qualifier.json`.
3. The workflow opens with 10 nodes.

---

## Step 4 — Link credentials + paste Sheet ID

### 4.1 — Groq credential on `Qualify with AI`
1. Double-click **Qualify with AI**.
2. **Credential for Header Auth** → select your existing `Header Auth account` (the one with `Bearer gsk_...`).
3. Close.

### 4.2 — Google Sheets credential + ID on `Log to Sheets`
1. Double-click **Log to Sheets**.
2. **Credential for Google Sheets OAuth2 API** → select your new sheets credential.
3. **Document** field → click the dropdown:
   - It should list your sheets — pick `Inbound Leads`.
   - Or paste the Sheet ID directly using **By ID** mode.
4. **Sheet** field → select the **Leads** tab.
5. The **Columns** section should already show field-to-column mappings — leave them as-is.
6. Close.

### 4.3 — Gmail credential on `Send Reply Email`
1. Double-click **Send Reply Email**.
2. **Credential for Gmail OAuth2 API** → select your existing Gmail credential.
3. Close.

### 4.4 — Edit your sender details
1. Double-click **Draft Reply Email**.
2. Near the top of the code, change these constants to your real info:
   ```js
   const SENDER_NAME    = 'Alex Morgan';
   const SENDER_TITLE   = 'Account Executive';
   const COMPANY_NAME   = 'Acme Solutions';
   const COMPANY_URL    = 'https://acme.example.com';
   const CALENDAR_LINK  = 'https://calendly.com/acme-alex/30min';
   ```
3. Close.

### 4.5 — Save the workflow
Click **Save** (or `Ctrl+S`).

---

## Step 5 — Activate & get the webhook URL

1. Toggle **Inactive → Active** (top right).
2. Double-click **Receive Lead** → copy the **Production URL**.
   - This workspace (production): `https://fahad012.app.n8n.cloud/webhook/lead`
   - This workspace (test): `https://fahad012.app.n8n.cloud/webhook-test/lead`
   - Local: `http://localhost:5678/webhook/lead`

If you're using the test URL (`/webhook-test/lead`), remember: it only works once per click of "Listen for Test Event".

---

## Step 6 — Test it

The included `test-lead.ps1` has **three built-in personas** so you can verify every branch of the workflow.

### Hot lead (score ~9) — should auto-reply
```powershell
cd "C:\Users\fahad\OneDrive\Desktop\Lead Qualifier"
.\test-lead.ps1 -Persona hot
```
Expected:
- Console shows `9/10 (HOT)` in red
- `AUTO-REPLY SENT` line at the bottom
- An HTML email arrives in the inbox of `jordan.reeves@flexpoint-saas.com` (you can override this with `-Email` to send to yourself)
- A new row appears in your Google Sheet

### Warm lead (score ~5-6) — logged, no email
```powershell
.\test-lead.ps1 -Persona warm
```
Expected:
- Console shows `5/10 (WARM)` in yellow
- `Lead logged but NOT auto-replied (score below 7)` at the bottom
- A new row appears in your Google Sheet

### Cold / spam lead (score ~1-3) — logged, no email
```powershell
.\test-lead.ps1 -Persona cold
```
Expected:
- Console shows low score in gray
- Logged to sheet, no email sent

### Custom lead (override fields)
```powershell
.\test-lead.ps1 -Persona hot -Email "fa7793876@gmail.com" -Name "Test User"
```
Use your own email if you want to actually receive the auto-reply.

### Send the auto-reply to yourself (recommended for first test)
```powershell
.\test-lead.ps1 -Persona hot -Email "fa7793876@gmail.com"
```

### Send a raw lead JSON file
```powershell
.\test-lead.ps1 -BodyFile .\real-lead-export.json
```

---

## All script parameters

| Parameter | Default | Purpose |
|---|---|---|
| `-WebhookUrl` | `.../webhook-test/lead` | The n8n webhook URL |
| `-Persona` | `hot` | One of: `hot`, `warm`, `cold`, `custom` |
| `-Name` | persona default | Override lead's name |
| `-Email` | persona default | Override lead's email (use this to send auto-reply to yourself) |
| `-Company` | persona default | Override company |
| `-Phone` | persona default | Override phone |
| `-Role` | persona default | Override role/title |
| `-Message` | persona default | Override the lead's message |
| `-Source` | `test-script` | Tag the source for analytics |
| `-BodyFile` | — | Send a raw JSON file as the entire body |
| `-OutDir` | `.\output` | Where to save the response JSON |

---

## Webhook payload — what to send

The workflow accepts **flexible JSON shapes**. The minimum required fields are `email` and `message`.

### Standard shape (recommended)
```json
{
  "name": "Jane Doe",
  "email": "jane@example.com",
  "company": "Acme Corp",
  "phone": "+1 555 0100",
  "role": "Director of Ops",
  "message": "We have 200 employees and are looking for...",
  "source": "wordpress-contact-form"
}
```

### Typeform shape (auto-detected)
If `form_response` is present at the root, the workflow parses Typeform's standard payload (matches fields by `ref` keyword like `email`, `name`, `company`, `message`).

### Field aliases (auto-detected)
The normalizer accepts these alternative field names:
- **Name:** `name`, `full_name`, `fullName`, `firstName` + `lastName`
- **Email:** `email`, `email_address`, `emailAddress`
- **Company:** `company`, `organization`, `business`, `company_name`
- **Message:** `message`, `comment`, `inquiry`, `details`, `notes`
- **Phone:** `phone`, `phone_number`, `phoneNumber`

---

## Wire it into a real source

### WordPress (Contact Form 7 / WPForms)
Use a webhook plugin like **WPForms Webhooks** or **CF7 to Webhook**:
- Webhook URL: `https://fahad012.app.n8n.cloud/webhook/lead`
- Method: POST
- Content-Type: `application/json`
- Body: map your form fields to `name`, `email`, `company`, `message`

### Typeform
- Form → **Connect → Webhooks → + Add a webhook**.
- Endpoint: your `/webhook/lead` URL.
- No mapping needed — the normalizer handles `form_response` directly.

### Custom website (HTML/JS form)
```html
<form id="contact">
  <input name="name" required />
  <input name="email" type="email" required />
  <input name="company" />
  <textarea name="message" required></textarea>
  <button type="submit">Submit</button>
</form>

<script>
document.getElementById('contact').addEventListener('submit', async (e) => {
  e.preventDefault();
  const form = e.target;
  const payload = Object.fromEntries(new FormData(form));
  payload.source = 'website-contact-form';

  const res = await fetch('https://fahad012.app.n8n.cloud/webhook/lead', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload)
  });
  const data = await res.json();
  if (data.success) {
    alert('Thanks! We’ll be in touch shortly.');
  }
});
</script>
```

### HubSpot Form
Use HubSpot's **Workflows → Trigger a webhook** action. Send the contact's properties as JSON body.

---

## What gets logged in Google Sheets

Every inbound lead — hot, warm, or cold — appends a new row:

| Column | Example |
|---|---|
| Timestamp | `2026-05-15T14:30:22.000Z` |
| Source | `wordpress` or `typeform` or `test-script` |
| Name | `Jordan Reeves` |
| Email | `jordan@flexpoint-saas.com` |
| Company | `FlexPoint SaaS` |
| Phone | `+1 415 555 0142` |
| Message | (raw inquiry text) |
| Intent Score | `9` |
| Lead Quality | `hot` |
| Use Case | `Replace Zapier for high-volume automation` |
| Urgency | `high` |
| Company Size | `51-200` |
| Role | `VP Engineering` |
| Industry | `SaaS` |
| Buying Signals | `budget approved \| 3-week timeline \| 4 engineers` |
| Concerns | `rate limits \| SOC 2 compliance` |
| Next Step | `demo` |
| Auto-Replied | `Yes` |
| Score Reasoning | (1-2 sentence justification) |

---

## Error handling matrix

| Failure | Response | Status |
|---|---|---|
| Missing email | `{ success: false, errors: ["email is required"] }` | 400 |
| Invalid email | `errors: ["email is invalid"]` | 400 |
| Message < 5 chars | `errors: ["message is required (min 5 characters)"]` | 400 |
| Message > 10000 chars | `errors: ["message is too long"]` | 400 |
| Groq API error | `errorCode: "AI_API_ERROR"` | 200 with `success: false` |
| AI returned non-JSON | `errorCode: "AI_PARSE_ERROR"` | 200 with `success: false` |
| Sheets append fails | Workflow halts; error visible in n8n Executions tab | — |
| Gmail send fails | Workflow halts; error visible in n8n Executions tab | — |

---

## Tuning the qualification threshold

Want to auto-reply only to scores ≥ 8 instead of ≥ 7?

1. Double-click **Is Hot Lead?**.
2. Change `7` to `8` in the condition.
3. Save.

You can also change what "hot" means for logging:
- Open **Parse AI Output**
- Find the line `const quality = score >= 7 ? 'hot' : (score >= 5 ? 'warm' : 'cold');`
- Adjust thresholds to taste.

---

## Customizing the reply email

Open **Draft Reply Email** and edit:

| What | Where |
|---|---|
| Sender name / title / company | Top constants (`SENDER_NAME`, `SENDER_TITLE`, etc.) |
| Calendar booking link | `CALENDAR_LINK` constant |
| CTA wording per next-step type | The `nextStepCta` object |
| Visual style (colors, fonts) | Inline CSS in the `html` template literal |
| Closing line | The signature block at the bottom |

---

## Troubleshooting

### `400 Bad Request - "email is required"`
Your payload is missing `email`. Either pass it directly or check that the form's submitted field name is something the normalizer recognizes (see Field aliases above).

### Google Sheets node error: `The resource you are requesting could not be found`
The Sheet ID is wrong, or the OAuth credential's account doesn't have access to that sheet. Open the sheet in a browser — does that Google account own it or have edit access? Also check the **Sheet** field is set to `Leads` (the tab name, case-sensitive).

### Auto-reply not arriving
1. Open the latest run in n8n's **Executions** tab.
2. Check the `Is Hot Lead?` node — did it route to `true`? If not, the score was < 7.
3. Check the `Send Reply Email` node output for an error.
4. Check the recipient's spam folder.

### AI scores feel too generous
Lower the temperature: open `Qualify with AI` → in the JSON body change `"temperature": 0.2` to `"temperature": 0.05`.

Or add a stricter rubric line to the system prompt:
```
Be skeptical. A score of 7+ should be reserved for leads with at least two of: explicit budget, named decision-maker, specific timeline, or detailed technical requirements.
```

---

## Folder structure

```
Lead Qualifier/
├── lead-qualifier.json     ← The n8n workflow (import this into n8n)
├── test-lead.ps1           ← PowerShell test script (3 personas + custom)
├── LEAD_QUALIFIER.md       ← This file
└── output/                 ← Auto-created. Stores every test run's JSON response
```

The webhook path `/lead` won't collide with other workflows in the same n8n workspace as long as nothing else also listens on `/lead`.

---

## Quick reference

```powershell
# Set up once
cd "C:\Users\fahad\OneDrive\Desktop\Lead Qualifier"

# Default webhook target inside test-lead.ps1:
#   https://fahad012.app.n8n.cloud/webhook-test/lead

# Test the hot path (auto-reply to a real address you own)
.\test-lead.ps1 -Persona hot -Email "fa7793876@gmail.com"

# Test the warm path (logged, no email)
.\test-lead.ps1 -Persona warm

# Test validation rejection
.\test-lead.ps1 -Email "" -Persona custom

# Send a real export
.\test-lead.ps1 -BodyFile .\hubspot-export.json

# Point at a different URL (e.g. the production endpoint after you activate the workflow)
.\test-lead.ps1 -Persona hot -WebhookUrl "https://fahad012.app.n8n.cloud/webhook/lead"
```

Tell me how the first run goes and we'll tune the prompt or the threshold from there.
