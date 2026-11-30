# App Review resubmission kit (not committed)

## 1. Text for App Store Connect → App Review Information → Notes
(Under 4,000 characters. Paste as is, then replace the video link. The demo email and
password go in the Sign-In fields, not here.)

```
SCREEN RECORDING (physical iPhone, latest iOS): <PASTE VIDEO LINK HERE>
It starts at app launch and shows sign-up, login, Circle posting, reporting, blocking, AI consent and account deletion.

1. PURPOSE AND AUDIENCE
Me Time Club is a daily wellness companion for mothers (adults 18+). It helps with the mental load of motherhood: a gentle AI-written daily page, a journal with mood tracking, saved memories, a calendar with tasks and cycle notes, and Circle, a small community where mothers share and support each other. It is a personal companion, not medical care, and makes no medical claims.

2. HOW TO ACCESS THE APP
Sign in with the demo account in the Sign-In fields (choose "Sign in with email" on the first screen). Sign in with Apple and Google also work.
Tabs: Home (check in, "Open My Daily Page"), Calendar, Memories, Journal, Circle, Me.
- Home: pick a feeling, write or tap the mic, tap "Open My Daily Page". The first time, an AI consent prompt appears; tap Allow.
- Circle: write a post and tap Share. The first time, the Community Guidelines appear; tap "I agree".
- Me: profile, Blocked members, Support & Guidelines, Privacy Policy, Log Out, Delete My Account.

3. USER-GENERATED CONTENT SAFETY (Guideline 1.2)
- Members must agree to Community Guidelines (no tolerance for objectionable content or abusive users) before posting or replying.
- Posts and comments are screened by a language filter.
- Every post and comment by another member has a ⋯ menu with "Report" and "Block this member". Reporting hides the content for the reporter immediately and sends it to our review queue; content reported by several members is hidden for everyone until reviewed.
- Blocking removes that member's posts and comments from the blocker's view, and the blocker's from theirs. Blocked members are listed under Me → Blocked members, where they can be unblocked.
- We review every report within 24 hours and remove content or suspend accounts that break the guidelines.
- Contact: metimeclubbymom@gmail.com. Support page: https://api.momtimeclub.com/support

4. ACCOUNT DELETION
Me → Delete My Account permanently deletes the account and all content.

5. EXTERNAL SERVICES
- Firebase Authentication (Sign in with Apple, Google sign-in)
- Our own backend, api.momtimeclub.com (accounts, journal, calendar, Circle)
- Amazon S3 (profile and memory photos)
- Anthropic and OpenAI APIs (generate the daily page and reflections from the text the member enters; members are asked for permission first)
- Apple Speech framework (voice input, processed on device)
No payment processors, no ads, no analytics or tracking SDKs, no in-app purchases.

6. REGIONS
The app works the same in every region. It is English only. There are no regional differences in features or content.

7. REGULATED INDUSTRY
Not applicable. No financial, medical or gambling features, and no third-party protected content.
```

## 2. Recording script (2 to 3 minutes, on a physical iPhone, latest iOS)
Use Control Center → Screen Recording, with the microphone off.
1. Delete the app, install build 21 from TestFlight, and launch it. The video starts on the launch screen.
2. Sign in with email as the demo account. (Optionally show "Sign in with Apple".)
3. Home: pick a feeling, tap "Open My Daily Page". Show the AI consent prompt, tap Allow, show the page.
4. Calendar, Memories, Journal: open each for a few seconds.
5. Circle: tap Share on a post. Show the Community Guidelines, tap "I agree", and post.
6. Tap ⋯ on another member's post → Report post → pick a reason → Send report. Show that it disappears.
7. Tap ⋯ on another post → Block this member → Block. Show it disappears.
8. Me → Blocked members. Show the list, then Unblock.
9. Me → Support & Guidelines opens the support page.
10. Me → Delete My Account → confirm. (Use a separate throwaway account so the demo account is kept.)

## 3. Before you record
- Deploy the Rails branch and run its migration.
- The demo account needs another member's posts to report and block. Create 2 or 3 posts from a second test account.
- Keep the demo account out of the deletion step.
