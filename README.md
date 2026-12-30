# The Great JEE Lock In

A shared 16-member JEE/NEET study tracker built with React, TypeScript, Vite, Tailwind CSS, Supabase Auth/Postgres/RLS, Recharts and Lucide.

## What is included

- Email/password and Google OAuth sign-in.
- Admin-controlled, one-to-one account-to-roster linking. Members cannot choose or edit their roster identity.
- Exactly 16 seeded roster members, with Biology for NEET and Maths for JEE.
- One upserted daily entry per member/date, input validation, optional notes.
- Live shared leaderboard with Today / Last 7 days / All time views, per-subject counts, configurable score multiplier and streaks.
- Member profiles, daily history, 14-day study-hour and question charts.
- Admin account-linking console and score configuration.
- Supabase RLS: authenticated linked squad members can read squad data; entry mutations are restricted to the owner; admin RPCs enforce admin status.

## 1. Create Supabase project

1. Create a project at https://supabase.com/dashboard.
2. In **Project Settings → API**, copy the Project URL and publishable/anon key.
3. In **SQL Editor**, run `supabase/migrations/202612300001_initial.sql` in full.
4. In **Authentication → Providers → Email**, enable email/password. Choose whether email confirmation is required.
5. In **Authentication → URL Configuration**, set your local site URL (e.g. `http://localhost:5173`) and add your production Vercel URL to Redirect URLs.

## 2. Configure Google sign-in

1. In Google Cloud Console, create/select a project and configure the OAuth consent screen.
2. Create an OAuth Client ID of type **Web application**.
3. Add the Supabase callback URL shown in **Supabase → Authentication → Providers → Google** to Google's **Authorized redirect URIs**. It typically looks like `https://YOUR_PROJECT_REF.supabase.co/auth/v1/callback`.
4. Copy the Google Client ID and Client Secret into the Supabase Google provider settings and enable the provider.
5. Add local and production app URLs to Supabase Auth URL Configuration as above. Do not put the Google client secret in this repository.

## 3. Run locally

```bash
npm install
cp .env.example .env
# Set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY in .env
npm run dev
```

Open the Vite URL shown in the terminal. Build check: `npm run build`.

## 4. Onboard the 16 members securely

1. Each member registers using email/password or Google. They will see **Account awaiting approval** until linked.
2. The project owner / trusted operator links the first admin account in Supabase SQL Editor. Replace the email with the intended administrator's exact auth email:

```sql
-- First inspect the account and confirm it belongs to the intended administrator.
select id, email from auth.users where email = 'admin@example.com';
-- Replace the email and roster name with the verified admin account / approved member.
-- This one-time bootstrap is performed by the trusted project owner, not from the browser.
with chosen_user as (select id, email from auth.users where email = 'admin@example.com'),
     chosen_member as (select id, name, exam_type from public.roster where name = 'Shreyash' and claimed_by is null)
update public.roster r set claimed_by = u.id
from chosen_user u, chosen_member m where r.id = m.id;
insert into public.profiles(id, roster_id, display_name, exam_type, email, is_admin)
select u.id, r.id, r.name, r.exam_type, coalesce(u.email,''), true
from auth.users u cross join public.roster r
where u.email = 'admin@example.com' and r.name = 'Shreyash' and r.claimed_by = u.id
on conflict (id) do update set is_admin = true;
```

The first admin is bootstrapped by the project owner because no client-side user is allowed to self-assign admin. Choose the actual admin roster identity; do not use Shreyash if that is not the intended admin.

3. The administrator signs out and back in, opens **Admin console**, and links the remaining registered accounts to the correct unclaimed roster names. The database enforces one account per roster identity and one roster identity per account.
4. Ask members to verify their displayed exam and subject are correct. NEET users receive Biology, never Maths.

**Important:** Do not share the Supabase service-role key with users or add it to Vercel's `VITE_` variables. This app uses only the public anon/publishable key in the browser; privileged operations are restricted to SQL security-definer RPCs that check the admin profile.

## 5. Deploy to Vercel

1. Push this project to a private or public Git repository.
2. In Vercel, **Add New → Project**, import the repository.
3. Framework preset: Vite. Build command: `npm run build`; output directory: `dist`.
4. Add `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` in Vercel Project Settings → Environment Variables for Production (and Preview if required).
5. Deploy. Add the Vercel domain to Supabase Auth → URL Configuration → Site URL / Redirect URLs.
6. Test Google sign-in and email sign-in on the deployed domain.

## Security and behavior notes

- RLS is the authorization boundary, not the UI. Users cannot insert/update/delete another member's daily entries, nor update profiles/roster mappings from the client.
- A roster member is claimed atomically by `admin_link_member`; duplicate claims and already-linked auth users are rejected.
- Only a linked authenticated user can read roster/profile/entry data. Unlinked accounts cannot read squad data.
- Streaks count valid submitted entries with at least one positive study-hour or question value. If today has no entry, yesterday's streak remains current for the day.
- Leaderboard scores use the admin-configurable `score_per_hour` setting, default 10.
- The app has not been deployed or connected to a real Supabase project from this environment. Live multi-user operation begins after the setup above.

## Validation checklist

After configuration, test with at least two accounts (one JEE and one NEET):

- JEE form exposes Physics, Chemistry, Maths; NEET exposes Physics, Chemistry, Biology.
- Save today's entry twice; the same row is updated (unique `user_id, entry_date`).
- Attempt to update another user's row through the Supabase client; RLS must reject / affect zero rows.
- Sign in as an unlinked account; it must remain pending and have no squad data access.
- Link a roster name twice; the second attempt must fail.
- Check leaderboard totals against `questions + multiplier × hours` for each selected period.
- Confirm no-entry members are identified as having no entry, not represented as a confirmed zero-effort submission.
