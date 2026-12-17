# Merge conflict and how it was resolved

## Cause
Two branches were created from the same commit on `main`, and both edited the same line of `README.md`:

- `feature/health-check` changed it to `Project status: health monitoring added`
- `feature/setup-script` changed it to `Project status: automated setup added`

The first pull request merged cleanly. Git could not merge the second automatically,
because it had two different versions of one line and no way to know which was wanted.

## Resolution
1. Checked out `feature/setup-script` and ran `git merge main`, which reported the conflict.
2. Inspected the conflict markers. The captured output is in [evidence/merge-conflict.txt](evidence/merge-conflict.txt).
3. Replaced the conflicting block with a line that keeps both changes:
   `Project status: health monitoring and automated setup added`
4. Ran `git add README.md` and `git commit` to complete the merge.
5. Pushed the branch and merged the second pull request.
