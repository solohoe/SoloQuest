# Shared project instructions

Use native Swift and SwiftUI with iOS 18 as the deployment target. Keep source and XcodeGen configuration portable across Windows checkouts. Verify platform changes using the unsigned macOS workflow before requesting signing or distribution. Preserve migration compatibility and historical reward integrity. Never commit private user data or signing material. Record actual validation in PROJECT_STATUS.md. Public release, paid services, use of sensitive credentials and distribution require user approval.

## Agent handoff

Codex reads AGENTS.md and Claude Code reads CLAUDE.md. Both point here, so keep shared rules in this file and keep the two entry files equivalent.

1. Pull the latest main and read PROJECT_STATUS.md, ROADMAP.md, DATA_MODEL.md and TESTING.md before editing.
2. Continue from the first unchecked item in ROADMAP.md. Ship one milestone per commit, with its tests.
3. There is no local Swift toolchain on Windows or in cloud agent containers. Push to run the iOS Simulator workflow and treat its result as the build and test verification.
4. After each milestone, update PROJECT_STATUS.md, ROADMAP.md, CHANGELOG.md and, when the schema or tests change, DATA_MODEL.md and TESTING.md. After the simulator run passes, record its link and test counts in a follow-up commit marked [skip ci].
5. Bump Profile.currentVersion for persisted changes, keep new fields optional so older profiles decode, and extend ProfileBackup validation.
