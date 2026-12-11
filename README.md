# PMA RFP hub

One place for the team to answer an RFP: every question, requirement, rate line and attachment, with owners, due dates, files, comments and an approval step. Only the approver can approve an answer. When everything is approved, the hub writes the answers back into the client's workbook.

The whole site is `index.html` and `config.js`: no build step. Data and files live in Supabase. Styling follows `DESIGN.md`.

**No client content goes in this repo.** The repo is public so GitHub Pages can serve it. Questions, answers, rates and files are stored only in Supabase, and only signed-in team members can read them. Seed files and client workbooks are ignored by `.gitignore`.

## Roles

| Role | Can |
| --- | --- |
| Editor | Answer items, assign owners and due dates, upload files, comment, log issues, send answers for approval |
| Admin | Everything an editor can do, plus add and remove people, edit key dates and response details |
| Approver | Everything an admin can do, plus approve answers or send them back, and review uploads |
| Owner | Everything an admin can do, plus see the upload queue, save their own uploads straight away, and manage every role. Can't approve answers |

Only the approver or the owner can make someone an approver, and only the owner can make someone an owner. The database enforces these rules, not just the site. If anyone changes an approved answer, it goes back to Drafting and needs approval again.

## Setting up (once)

### 1. Supabase project

1. In Supabase, create a new project (for example `pma-rfp-hub`). A separate project keeps the bid data away from other tools.
2. Open **SQL editor**, paste in all of `setup.sql`, and run it.
3. Open the RFP's seed file (sent separately, never committed). Put in the real email addresses at the top, then run it in the SQL editor.
4. Run the RFP's grids seed file the same way. It loads the SKUs for the storage positions grid and the zones for the delivery matrix.

### 2. Sign-in with PMA email addresses

1. Go to **Authentication**, then **Sign In / Providers**. Leave **Email** on and turn **Allow new users to sign up** off. With sign-up off, nobody can create an account in someone else's name.
2. Go to **Authentication**, then **Users**. For each person, click **Add user**, then **Create new user**. Enter their PMA email and a starting password, and tick **Auto Confirm User**. Send them the password separately. They can change it under **Account** in the hub.
3. Everyone also needs to be on the hub's **Team** page with the same email. People in the seed file are already there.
4. Go to **Authentication**, then **URL Configuration**, and set the Site URL to `https://formalitygroup.github.io/rfp-hub/`.

### 3. Connect the site

Copy the **Project URL** and **publishable key** from **Project Settings**, then **API Keys**, into `config.js`. Both are safe to be public, because every table only answers signed-in team members.

With `config.js` left empty, the site opens in demo mode with sample data.

### 4. Hosting

Go to **Settings**, then **Pages**, and choose **Deploy from a branch**: `main`, root. The site is served at https://formalitygroup.github.io/rfp-hub/

## Templates and uploads

The **Uploads** page and the **Download template** and **Upload template** buttons on each page cover items, the rate card, the delivery matrix, storage positions, issues, key dates and the team. A template downloads filled with what's in the hub now. Edit it in Excel, keep the column headings, and upload it. The hub shows every change, and anything it can't read, before saving. Grey columns are for reference and aren't uploaded. Leave ID blank to add a new issue or key date, and add a row with a new email to add someone to the team. One Upload button takes any template: the hub works out which template it is from the sheet name.

Uploads from editors and admins don't change anything straight away. They wait on the Uploads page for the approver, who sees each row with its value then, now and in the upload. The approver ticks the rows to apply, can approve those items at the same time, and can leave a note. Rows left unticked are marked "Not applied". The approver's own uploads save once confirmed. The owner can save straight away or send an upload to the approver.

## Microsoft 365 sign-in (later)

This needs someone with admin rights to PMA's Microsoft 365.

1. In the Azure portal, go to **Microsoft Entra ID**, then **App registrations**, then **New registration**. Name it "PMA RFP hub" and choose **Accounts in this organizational directory only**. Set the redirect URI to Web: `https://<project-ref>.supabase.co/auth/v1/callback`.
2. Under **Certificates & secrets**, create a client secret. Note the **Application (client) ID**, the secret's **Value** and the **Directory (tenant) ID**.
3. In Supabase, go to **Authentication**, then **Sign In / Providers**, then **Azure**. Turn it on and enter the client ID and secret. Set the Azure Tenant URL to `https://login.microsoftonline.com/<tenant-id>` so only PMA accounts can sign in.
4. Set `microsoft: true` in `config.js`. The sign-in page then shows **Sign in with Microsoft** above the password form. People still need to be on the Team page.

## Building the response

Click **Build response** and pick the client's workbook. You can upload it to Documents under "Client pack", or choose it from your computer. The hub writes approved answers into:

- tab 11: response in column E, attachment reference in column F
- tab 12: compliance in column F, comment in column G
- tab 13: AUD in column E, NZD in column F, comments in column G

- tab 6: our pallet, floor and bin positions in columns M to O, comment in column P
- tab 14: the delivery matrix in columns B to H, carriers and transit days in column I

Each answer is matched to its row by the ref, SKU or zone in column A. The tab structure is left as the client set it. Attachments go separately: the build report lists each attachment item with its linked files.

## Pricing

The Pricing page has the rate card, the delivery matrix and the storage positions as editable grids. Each cell saves when you leave it. Enter moves down a row and Esc undoes the cell you're in. The delivery matrix belongs to item D02 and storage positions to D01, so approving those items approves the whole grid. Changing any cell afterwards takes the approval away. The matrix shows last year's order volumes under each rate and estimates yearly delivery spend from them.

## Using it for another RFP

Run `setup.sql` in a fresh Supabase project, then write seed files for the new RFP using the same `insert into items (...)` and `insert into grid_rows (...)` shapes. If the client's workbook isn't laid out like this one, change `EXPORT_MAP` and `EXPORT_GRIDS` in `index.html` to match.
