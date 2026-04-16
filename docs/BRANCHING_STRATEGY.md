# Git Branching Strategy for sync-service

## Recommended Strategy: GitFlow Hybrid

We use a **modified GitFlow** strategy optimized for continuous delivery with three environments (QA, Staging, Production).

---

## Branch Structure

```
main (prod)          ← Production deployments (protected, requires approval)
  │
  ├── staging        ← Pre-production validation (protected)
  │     │
  │     └── qa       ← QA/Testing environment (protected)
  │           │
  │           └── feature/* ← Feature development branches
  │           └── bugfix/*  ← Bug fix branches
  │           └── hotfix/*  ← Production hotfixes
```

## Branch-to-Environment Mapping

| Branch    | Environment | Deployment Type | Approval Required |
|-----------|-------------|-----------------|-------------------|
| `qa`      | QA          | Automatic       | No                |
| `staging` | Staging     | Automatic       | No                |
| `main`    | Production  | Manual Gate     | Yes (2 approvers) |

---

## Workflow Rules

### 1. Feature Development
```bash
# Create feature branch from qa
git checkout qa
git pull origin qa
git checkout -b feature/JIRA-123-add-user-sync

# Work on feature
git add .
git commit -m "feat(JIRA-123): implement user sync endpoint"

# Push and create PR to qa
git push origin feature/JIRA-123-add-user-sync
```

### 2. PR to QA (Feature Complete)
- Create PR: `feature/JIRA-123` → `qa`
- Triggers: Build + Unit Tests + Code Quality (NO deployment)
- Required: 1 code review approval
- Auto-merge after approval and CI passes

### 3. QA to Staging Promotion
```bash
# After QA testing passes
git checkout staging
git pull origin staging
git merge qa
git push origin staging
```
- Creates PR: `qa` → `staging`
- Triggers: Full pipeline + Staging deployment
- Required: QA sign-off

### 4. Staging to Production Release
```bash
# After staging validation
git checkout main
git pull origin main
git merge staging
git push origin main
```
- Creates PR: `staging` → `main`
- Triggers: Full pipeline + Manual approval gate
- Required: 2 approvers (Tech Lead + DevOps)

---

## Branch Protection Rules

### `main` (Production)
```yaml
protection_rules:
  require_pull_request:
    required_approving_review_count: 2
    dismiss_stale_reviews: true
    require_code_owner_reviews: true
  require_status_checks:
    strict: true
    contexts:
      - "jenkins/build"
      - "jenkins/test"
      - "jenkins/sonarqube"
  require_linear_history: true
  allow_force_pushes: false
  allow_deletions: false
  required_conversation_resolution: true
```

### `staging`
```yaml
protection_rules:
  require_pull_request:
    required_approving_review_count: 1
    dismiss_stale_reviews: true
  require_status_checks:
    strict: true
    contexts:
      - "jenkins/build"
      - "jenkins/test"
  allow_force_pushes: false
  allow_deletions: false
```

### `qa`
```yaml
protection_rules:
  require_pull_request:
    required_approving_review_count: 1
  require_status_checks:
    contexts:
      - "jenkins/build"
      - "jenkins/test"
  allow_force_pushes: false
```

---

## Hotfix Workflow

For critical production bugs:

```bash
# Create hotfix from main
git checkout main
git pull origin main
git checkout -b hotfix/critical-fix-123

# Fix and commit
git add .
git commit -m "hotfix: fix critical sync issue"

# Create PR directly to main (emergency)
git push origin hotfix/critical-fix-123

# After production fix, backport to staging and qa
git checkout staging && git merge main
git checkout qa && git merge staging
```

---

## Preventing Accidental Production Deployments

### 1. Jenkins Manual Approval Gate
```groovy
stage('Deploy to Production') {
    when { branch 'main' }
    steps {
        input message: 'Deploy to Production?',
              submitter: 'tech-lead,devops-team',
              parameters: [
                  string(name: 'RELEASE_NOTES', description: 'Release notes')
              ]
    }
}
```

### 2. Branch Protection (GitHub/GitLab)
- Require PR reviews before merge
- Require CI status checks to pass
- No direct pushes to protected branches

### 3. Environment-Specific Jenkins Credentials
- Separate credentials per environment
- Production credentials restricted to specific Jenkins jobs

### 4. Deployment Windows
- Production deployments only during approved windows
- Configured via Jenkins shared library or environment check

---

## Git Commands Reference

### Daily Development
```bash
# Start new feature
git checkout qa && git pull
git checkout -b feature/JIRA-XXX-description

# Sync with qa (rebase preferred)
git fetch origin
git rebase origin/qa

# Push feature branch
git push -u origin feature/JIRA-XXX-description
```

### Release Promotion
```bash
# QA → Staging
git checkout staging && git pull
git merge --no-ff qa -m "Release: promote QA to Staging"
git push

# Staging → Production
git checkout main && git pull
git merge --no-ff staging -m "Release: v1.2.3 to Production"
git tag -a v1.2.3 -m "Release v1.2.3"
git push && git push --tags
```

### Emergency Rollback
```bash
# Revert last commit on main
git checkout main
git revert HEAD
git push

# Or reset to specific tag
git reset --hard v1.2.2
git push --force-with-lease
```
