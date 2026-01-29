# Repository Synchronization Strategy

## Current Situation

- **Web Repo**: `Circaevum/three-circa` (`@yang/web/circaevum/`)
- **Unity Repo**: `Circaevum/TimeBox` (`@yang/unity/TimeBox/`)
- **Shared Spec**: `@yang/spec/` (needs to be accessible to both repos)

## Recommended Approach: Separate Spec Repository with Git Submodules

### Option 1: Git Submodules (Recommended)

Create a dedicated `circaevum-spec` repository and include it as a submodule in both repos.

#### Setup

1. **Create new spec repository:**
   ```bash
   # Create new repo on GitHub: Circaevum/circaevum-spec
   cd /Users/adamsauer/Documents/GitHub/CIR/yang
   git init spec
   cd spec
   # Copy all spec files here
   git add .
   git commit -m "Initial spec commit"
   git remote add origin git@github.com:Circaevum/circaevum-spec.git
   git push -u origin main
   ```

2. **Add submodule to Web repo:**
   ```bash
   cd /Users/adamsauer/Documents/GitHub/CIR/yang/web/circaevum
   git submodule add git@github.com:Circaevum/circaevum-spec.git spec
   git commit -m "Add spec submodule"
   git push
   ```

3. **Add submodule to Unity repo:**
   ```bash
   cd /Users/adamsauer/Documents/GitHub/CIR/yang/unity/TimeBox
   git submodule add git@github.com:Circaevum/circaevum-spec.git Assets/Circaevum/Spec
   git commit -m "Add spec submodule"
   git push
   ```

#### Usage

**Updating spec:**
```bash
cd /Users/adamsauer/Documents/GitHub/CIR/yang/spec
# Make changes
git add .
git commit -m "Update VEVENT schema"
git push
```

**Updating submodules in consuming repos:**
```bash
# In Web repo
cd /Users/adamsauer/Documents/GitHub/CIR/yang/web/circaevum
git submodule update --remote spec
git commit -m "Update spec submodule"
git push

# In Unity repo
cd /Users/adamsauer/Documents/GitHub/CIR/yang/unity/TimeBox
git submodule update --remote Assets/Circaevum/Spec
git commit -m "Update spec submodule"
git push
```

**Cloning repos with submodules:**
```bash
# Clone with submodules
git clone --recursive git@github.com:Circaevum/three-circa.git

# Or if already cloned
git submodule update --init --recursive
```

#### Pros
- ✅ Single source of truth
- ✅ Version controlled
- ✅ Standard Git workflow
- ✅ Can reference specific spec versions
- ✅ Works well for markdown/docs

#### Cons
- ⚠️ Requires submodule knowledge
- ⚠️ Slightly more complex workflow
- ⚠️ Need to remember to update submodules

---

### Option 2: Git Subtree (Alternative)

Similar to submodules but merges spec directly into each repo.

#### Setup

```bash
# In Web repo
cd /Users/adamsauer/Documents/GitHub/CIR/yang/web/circaevum
git subtree add --prefix=spec git@github.com:Circaevum/circaevum-spec.git main --squash
```

#### Usage

**Pulling updates:**
```bash
git subtree pull --prefix=spec git@github.com:Circaevum/circaevum-spec.git main --squash
```

**Pushing changes:**
```bash
git subtree push --prefix=spec git@github.com:Circaevum/circaevum-spec.git main
```

#### Pros
- ✅ Simpler for contributors (no submodule commands)
- ✅ Spec files appear directly in repo
- ✅ No separate submodule checkout needed

#### Cons
- ⚠️ More complex merge history
- ⚠️ Requires subtree commands
- ⚠️ Can have merge conflicts

---

### Option 3: NPM Package / Unity Package (For Code-Based Specs)

If specs include code (validators, adapters), package them.

#### For Web (NPM)

```json
// package.json in spec repo
{
  "name": "@circaevum/spec",
  "version": "1.0.0",
  "main": "index.js",
  "types": "index.d.ts"
}
```

```bash
# In Web repo
npm install @circaevum/spec
```

#### For Unity (Unity Package)

Create a Unity package from spec repo and install via:
- Git URL in Package Manager
- Local package
- UPM (Unity Package Manager)

#### Pros
- ✅ Works well for code-based specs
- ✅ Versioned via package managers
- ✅ Easy to import/use

#### Cons
- ⚠️ Overkill for markdown-only specs
- ⚠️ Requires build/publish process

---

### Option 4: Copy-Based with Sync Script

Simple script that copies spec files to both repos.

#### Setup

```bash
# Create sync script
cat > /Users/adamsauer/Documents/GitHub/CIR/yang/sync-spec.sh << 'EOF'
#!/bin/bash
SPEC_DIR="/Users/adamsauer/Documents/GitHub/CIR/yang/spec"
WEB_SPEC="/Users/adamsauer/Documents/GitHub/CIR/yang/web/circaevum/spec"
UNITY_SPEC="/Users/adamsauer/Documents/GitHub/CIR/yang/unity/TimeBox/Assets/Circaevum/Spec"

# Copy to Web
rsync -av --delete "$SPEC_DIR/" "$WEB_SPEC/"

# Copy to Unity
rsync -av --delete "$SPEC_DIR/" "$UNITY_SPEC/"

echo "Spec synced to both repos"
EOF

chmod +x sync-spec.sh
```

#### Usage

```bash
# After updating spec
./sync-spec.sh
cd web/circaevum && git add spec && git commit -m "Update spec"
cd ../../unity/TimeBox && git add Assets/Circaevum/Spec && git commit -m "Update spec"
```

#### Pros
- ✅ Simple and straightforward
- ✅ No Git complexity
- ✅ Easy to understand

#### Cons
- ⚠️ Manual process
- ⚠️ Can get out of sync
- ⚠️ No version tracking
- ⚠️ Duplicate files in repos

---

## Recommendation: Git Submodules

**Best for:**
- Markdown/documentation specs
- Multiple repos needing same spec
- Version control requirements
- Team collaboration

**Implementation Steps:**

1. Create `Circaevum/circaevum-spec` repository
2. Move current `@yang/spec/` content to new repo
3. Add as submodule to both `three-circa` and `TimeBox`
4. Document submodule workflow for team

## Alternative: Hybrid Approach

Use **Git Submodules** for documentation, but also create:

- **NPM package** (`@circaevum/spec`) for Web - includes validators, adapters
- **Unity Package** for Unity - includes C# models, validators

This gives you:
- Docs in submodule (easy to read/edit)
- Code in packages (easy to import/use)

## Migration Plan

### Phase 1: Create Spec Repo

```bash
# 1. Create new repo on GitHub: Circaevum/circaevum-spec
# 2. Initialize and push current spec
cd /Users/adamsauer/Documents/GitHub/CIR/yang
git clone git@github.com:Circaevum/circaevum-spec.git spec-repo
cp -r spec/* spec-repo/
cd spec-repo
git add .
git commit -m "Initial spec from local"
git push
```

### Phase 2: Add to Web Repo

```bash
cd /Users/adamsauer/Documents/GitHub/CIR/yang/web/circaevum
# Remove old spec directory if exists
rm -rf spec
# Add submodule
git submodule add git@github.com:Circaevum/circaevum-spec.git spec
git commit -m "Add spec submodule"
git push
```

### Phase 3: Add to Unity Repo

```bash
cd /Users/adamsauer/Documents/GitHub/CIR/yang/unity/TimeBox
# Create directory if needed
mkdir -p Assets/Circaevum
# Add submodule
git submodule add git@github.com:Circaevum/circaevum-spec.git Assets/Circaevum/Spec
git commit -m "Add spec submodule"
git push
```

### Phase 4: Update Documentation

Update all references from `@yang/spec/` to:
- Web: `spec/` (submodule)
- Unity: `Assets/Circaevum/Spec/` (submodule)

## CI/CD Integration

### GitHub Actions: Auto-Update Submodules

Create `.github/workflows/update-spec.yml` in both repos:

```yaml
name: Update Spec Submodule
on:
  schedule:
    - cron: '0 0 * * *'  # Daily
  workflow_dispatch:

jobs:
  update:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
        with:
          submodules: true
      - name: Update submodule
        run: |
          git submodule update --remote spec
          git config user.name "github-actions"
          git config user.email "github-actions@github.com"
          git add spec
          git commit -m "Update spec submodule" || exit 0
          git push
```

## Best Practices

1. **Version Tags**: Tag spec repo releases (e.g., `v1.0.0`)
2. **Changelog**: Maintain `CHANGELOG.md` in spec repo
3. **Breaking Changes**: Use semantic versioning
4. **Documentation**: Document submodule workflow in each repo's README
5. **Automation**: Use CI/CD to auto-update submodules

## Quick Reference

### Common Submodule Commands

```bash
# Initialize submodules after clone
git submodule update --init --recursive

# Update to latest spec
git submodule update --remote spec

# Update all submodules
git submodule update --remote

# Check submodule status
git submodule status

# Remove submodule (if needed)
git submodule deinit spec
git rm spec
rm -rf .git/modules/spec
```
