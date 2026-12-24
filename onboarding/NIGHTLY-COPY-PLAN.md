# The nightly portal copy: technical notes

Build order 5 (Tim, 20 December 2026; "Build it, AWS Auckland", 25 December 2026). The plan for Tim is linked from the central build plan.
These are the technical notes for the portal's side. The job itself, the AWS set-up page and the restore steps are in the private
repository McGuireRE/dunnerstunner-copy.

## What happens each night
1. A timed job in the private repository starts (1:17am NZ in winter, 2:17am in summer, and three hours later if there is no copy yet).
2. It proves who it is with GitHub's own signed identity token, to `portal-copy` (this repository) and to AWS. No key is stored anywhere.
3. `portal-copy` opens the read-only role `portal_copy` with a one-time password for at most three hours (migration 080).
4. The job copies the database (public, auth, storage, supabase_migrations) in one snapshot, then every uploaded file not copied before.
5. Everything lands in one private AWS bucket in Auckland, locked on arrival for 35 days in compliance mode: nobody can change or delete it,
   the account's owner included. A keeper inside AWS renews the locks of what is still kept.
   A file that can't be copied never costs the database's copy: that night is kept, but reported and not counted as good.
6. The job says how it went, and the role is shut again.

Kept: every night for 35 days, and each month's end for a year. A file deleted from the portal stays about a year in the copy.

## How Tim hears
`copy_watch_check` runs in the database at :07 and :37, from 9am to 8pm NZ, separate from the job. No good copy since midnight, a test
restore that failed or is over 35 days old, or a clean-up in AWS that stopped: one line in Needs you (`copy_alerts`) and one email, again
after three days while it stays open. The next good run settles it. Nothing is raised before the first good copy.

## The monthly proof
On the 3rd of each month the newest copy is rebuilt on a throwaway computer. Every table's row count and fingerprint must equal what was
read on the night, every file must be there at the right size, and up to 450 are opened and checked. The live portal is never opened.

## What it does not hold
The edge functions' secrets, the vault, and Supabase's project settings. A rebuild in a new project means signing email, texting, the AI and
DwellHub in again. The steps are in the private repository's RESTORE.md.

## Going live (each step only after Tim's "ready", then "put it live")
1. Practice run on live: `node onboarding/tests/portal-copy-rollback.js`, sent with a 20 second statement timeout. It raises, so nothing stays.
2. Tim opens the AWS account (Paid plan: the Free plan closes itself after six months), turns on two-step sign-in and the Auckland region
   (ap-southeast-6), and uploads `aws/setup.yaml` in CloudFormation with that region chosen (it refuses any other). If it fails, he stops and says so. He sends the 12-digit account number, which is not a key.
3. The migration (check its number against main first), then merge to main, then deploy `portal-copy` pinned to the merge commit, JWT check
   off, as its header says.
4. The private repository: the variable AWS_ACCOUNT, then its own pull request to main. That starts the timed job.
5. The job tries both of Supabase's pooler addresses and drops the wrong one; its log says which, so leave only that one in
   `nightly.yml`. Run the copy by hand once, then the test restore. Both must pass. (If the
   portal lists even one file its storage doesn't have, the first night says so and doesn't count as good. A run the next night does.)
6. Record it on the state page, with the undo.

## Undo
Turn the private repository's two workflows off. Then the undo notes at the top of the migration, and delete the `portal-copy` function.
The copies in Auckland stay until their locks run out.

## Tests
`portal-copy-fn.test.js` (who is let in, the one-time password, the email), `portal-copy.test.js` (the Needs you line),
`portal-copy-rollback.js` with `portal-copy-standin.sql` (the migration), and the private repository's `tests/run.py` (a made-up portal
copied and restored end to end, through this repository's real migration and handler).
