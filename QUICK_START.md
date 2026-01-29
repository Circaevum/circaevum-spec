# Quick Start: Setting Up Spec Repository

## Current State

- ✅ Spec files are in `@yang/spec/` (local)
- ⚠️ Old spec directory exists in `@yang/web/circaevum/spec/` (should be removed)
- ⚠️ Need to create GitHub repo and add as submodule to both repos

## Step-by-Step Setup

### 1. Create GitHub Repository

1. Go to GitHub and create new repository: `Circaevum/circaevum-spec`
2. Make it public (or private if preferred)
3. Don't initialize with README (we'll push existing content)

### 2. Initialize Spec Repository

```bash
cd /Users/adamsauer/Documents/GitHub/CIR/yang/spec
git init
git add .
git commit -m "Initial spec: RFC 5545 VEVENT, API contract, Nakama schema"
git branch -M main
git remote add origin git@github.com:Circaevum/circaevum-spec.git
git push -u origin main
```

### 3. Add to Web Repo (three-circa)

```bash
cd /Users/adamsauer/Documents/GitHub/CIR/yang/web/circaevum

# Remove old spec directory (if it exists)
rm -rf spec

# Add as submodule
git submodule add git@github.com:Circaevum/circaevum-spec.git spec

# Commit
git add .gitmodules spec
git commit -m "Add spec submodule"
git push
```

### 4. Add to Unity Repo (TimeBox)

```bash
cd /Users/adamsauer/Documents/GitHub/CIR/yang/unity/TimeBox

# Create directory if needed
mkdir -p Assets/Circaevum

# Add as submodule
git submodule add git@github.com:Circaevum/circaevum-spec.git Assets/Circaevum/Spec

# Commit
git add .gitmodules Assets/Circaevum/Spec
git commit -m "Add spec submodule"
git push
```

### 5. Verify Setup

```bash
# Check Web repo
cd /Users/adamsauer/Documents/GitHub/CIR/yang/web/circaevum
git submodule status
# Should show: spec (commit-hash)

# Check Unity repo
cd /Users/adamsauer/Documents/GitHub/CIR/yang/unity/TimeBox
git submodule status
# Should show: Assets/Circaevum/Spec (commit-hash)
```

## Daily Workflow

### Updating Spec

```bash
# 1. Make changes to spec
cd /Users/adamsauer/Documents/GitHub/CIR/yang/spec
# Edit files...
git add .
git commit -m "Update VEVENT schema: add recurrence support"
git push

# 2. Update in Web repo
cd /Users/adamsauer/Documents/GitHub/CIR/yang/web/circaevum
git submodule update --remote spec
git add spec
git commit -m "Update spec submodule"
git push

# 3. Update in Unity repo
cd /Users/adamsauer/Documents/GitHub/CIR/yang/unity/TimeBox
git submodule update --remote Assets/Circaevum/Spec
git add Assets/Circaevum/Spec
git commit -m "Update spec submodule"
git push
```

### Cloning Repos (For Team Members)

```bash
# Clone with submodules
git clone --recursive git@github.com:Circaevum/three-circa.git
git clone --recursive git@github.com:Circaevum/TimeBox.git

# Or if already cloned
git submodule update --init --recursive
```

## Troubleshooting

### Submodule shows as modified but no changes

```bash
# This is normal - submodule points to specific commit
# To update to latest:
git submodule update --remote spec
```

### Submodule is empty after clone

```bash
# Initialize submodules
git submodule update --init --recursive
```

### Need to update submodule to specific version

```bash
cd spec  # or Assets/Circaevum/Spec
git checkout v1.0.0  # or specific commit
cd ..
git add spec
git commit -m "Pin spec to v1.0.0"
```

## File Structure After Setup

```
Circaevum/
├── circaevum-spec/          # Standalone spec repo
│   ├── schemas/
│   ├── api/
│   ├── algorithms/
│   └── nakama/
│
├── three-circa/             # Web repo
│   └── spec/                 # Submodule → circaevum-spec
│
└── TimeBox/                 # Unity repo
    └── Assets/
        └── Circaevum/
            └── Spec/         # Submodule → circaevum-spec
```

## Next Steps

1. ✅ Create `circaevum-spec` repo on GitHub
2. ⏭️ Push current spec content
3. ⏭️ Add submodule to Web repo
4. ⏭️ Add submodule to Unity repo
5. ⏭️ Update documentation references
6. ⏭️ Set up CI/CD auto-update (optional)
