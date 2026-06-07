# Fixing Submodule Setup

## Current Status

✅ **Spec repo**: Created and pushed successfully  
✅ **Unity repo**: Submodule added correctly on `feature/ai-friendly-logging` branch  
✅ **Web repo**: Submodule added correctly on `xr-mode` branch  

## Issue

You're on feature branches, not `main`. The submodules are set up correctly, you just need to push your current branches.

## Solution

### For Web Repo (xr-mode branch)

```bash
cd /Users/adamsauer/Documents/GitHub/CIR/yang/web

# Check submodule is committed
git status

# Push current branch with upstream
git push --set-upstream origin xr-mode
```

### For Unity Repo (feature/ai-friendly-logging branch)

```bash
cd /Users/adamsauer/Documents/GitHub/CIR/yang/unity/TimeBox

# Check submodule is committed
git status

# Push current branch with upstream
git push --set-upstream origin feature/ai-friendly-logging
```

## Verify Setup

### Check Web Repo

```bash
cd /Users/adamsauer/Documents/GitHub/CIR/yang/web
git submodule status
# Should show: d7798e42ce7e0385afb52773782ff41dfab23a7c circaevum/spec (heads/main)
```

### Check Unity Repo

```bash
cd /Users/adamsauer/Documents/GitHub/CIR/yang/unity/TimeBox
git submodule status
# Should show: d7798e42ce7e0385afb52773782ff41dfab23a7c Assets/Circaevum/Spec (heads/main)
```

## Next Steps

### Option 1: Keep on Feature Branches

If you want to keep the submodule on your feature branches:

1. Push both branches as shown above
2. When you merge to `main`, the submodule will come with it
3. This is fine if you're actively working on these branches

### Option 2: Add to Main Branch

If you want the submodule on `main` immediately:

**Web repo:**
```bash
cd /Users/adamsauer/Documents/GitHub/CIR/yang/web
git checkout main
git merge xr-mode  # or cherry-pick the submodule commit
git push origin main
```

**Unity repo:**
```bash
cd /Users/adamsauer/Documents/GitHub/CIR/yang/unity/TimeBox
git checkout main
git merge feature/ai-friendly-logging  # or cherry-pick the submodule commit
git push origin main
```

## Submodule Paths

**Web repo**: Submodule is at `circaevum/spec/` (relative to repo root)  
**Unity repo**: Submodule is at `Assets/Circaevum/Spec/` (relative to repo root)

Both are correct! The web repo has `circaevum/` as a subdirectory, so the path is `circaevum/spec/`.

## Common Commands

### Update spec in both repos

```bash
# 1. Update spec repo
cd /Users/adamsauer/Documents/GitHub/CIR/yang/spec
git add .
git commit -m "Update spec"
git push

# 2. Update in Web repo
cd /Users/adamsauer/Documents/GitHub/CIR/yang/web
git submodule update --remote circaevum/spec
git add circaevum/spec
git commit -m "Update spec submodule"
git push

# 3. Update in Unity repo
cd /Users/adamsauer/Documents/GitHub/CIR/yang/unity/TimeBox
git submodule update --remote Assets/Circaevum/Spec
git add Assets/Circaevum/Spec
git commit -m "Update spec submodule"
git push
```

### Clone repos with submodules

```bash
# Web repo
git clone --recursive git@github.com:Circaevum/three-circa.git

# Unity repo
git clone --recursive git@github.com:Circaevum/TimeBox.git
```

## Troubleshooting

### Submodule shows as modified

```bash
# This is normal - it means the submodule points to a specific commit
# To update to latest:
git submodule update --remote circaevum/spec  # or Assets/Circaevum/Spec
```

### Submodule is empty

```bash
# Initialize submodules
git submodule update --init --recursive
```
