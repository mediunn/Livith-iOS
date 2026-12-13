# iOS-specific guidance

- Architecture, Store/MVI, modules and dependency direction: [architecture.md](architecture.md).
- Swift naming, access control and MARK: [code-convention.md](code-convention.md), [MARK template](../templates/mark-template.md).
- Tuist generation/build and xcodebuild test commands: [project-operations.md](project-operations.md).
- Swift test framework/naming details: [tdd.md](tdd.md). Verification policy and test ordering are defined only in [testing.md](testing.md).
- Existing sensitive config, token storage and input restrictions: [security.md](security.md). Do not inspect protected config bodies.
- QA, release branch lifecycle, CI build numbers and store submission: [release.md](release.md), [branch strategy](../git-branch-strategy.md).
- Keep historical archives in `docs/archive/` and preserve existing LIVD filenames. New records follow the common paths in [plan.md](plan.md).
