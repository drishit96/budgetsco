# Repository Guidelines

## Verified Commits
- Branch protection requires cryptographically verified commit signatures (`verified: true`). Always ensure every commit pushed to this repository is signed.
- **If a local GPG or SSH signing key is configured** (`git config --get commit.gpgsign` and `user.signingkey`), commit with `git commit -S` and verify with `git log -1 --show-signature`.
- **If no local signing key is available** (e.g., remote agent environments), create commits directly on the target feature branch using GitHub's GraphQL `createCommitOnBranch` mutation (`jq -n ... | gh api graphql --input -`, encoding files with `base64 -w0` under `fileChanges.additions` and passing `expectedHeadOid` matching the branch tip) so GitHub signs with `web-flow`.
  - Do **not** use plain unsigned `git commit`, REST `POST /repos/{owner}/{repo}/git/commits` (remains unsigned with user-to-server tokens), or REST `PUT /repos/{owner}/{repo}/contents/{path}` (returns HTTP 409 when verified signatures are enforced).
  - Do **not** create throwaway temporary branches — branch protection blocks deletion via the API (HTTP 422).
- After creating a remote signed commit, verify `data.createCommitOnBranch.commit.signature.isValid === true` and confirm `gh api repos/{owner}/{repo}/commits/<sha> --jq '.commit.verification'` reports `verified: true` and `reason: "valid"`.
- In single-branch clones where `origin/<branch>` is not tracked yet, sync locally with `git fetch origin +refs/heads/<branch>:refs/remotes/origin/<branch>`.

## Environment Setup
- Keep repository setup harness-agnostic: place portable setup commands in `package.json` scripts (e.g., `pnpm run setup:env`, named to avoid colliding with built-in `pnpm setup`) rather than committing agent-specific configs like `.agents/environment.json`.
- Keep `setup:env` free of secrets, machine-specific paths, and hard Docker requirements so it works across local machines, CI, and coding agents.
- Put any harness-specific boot logic (runtime switching, optional Docker image pre-pulling) outside the repository.
