# Git 브랜치 전략

작업 브랜치 이름과 이슈 생략 조건, 커밋·PR 작성, 푸시·머지 권한은 [공통 Git 규칙](rules/git.md)을 따른다. 이 문서는 iOS 배포를 시작하는 브랜치와 빌드 번호 관리 방법을 설명한다.

## 브랜치 종류

| 브랜치 | 역할 | 배포 트리거 |
|--------|------|-------------|
| `main` | 릴리즈 가능한 상태만. 프로덕션 소스. | push 시 App Store Connect 업로드(심사 미신청) |
| `develop` | 통합 브랜치. 기능 브랜치가 여기로 머지된다. | 없음 |
| `qa` | **배포 전용** 브랜치. 여기 머지될 때만 QA 배포. | push 시 TestFlight internal 업로드 |
| `release/<앱 버전>` | 배포할 develop 커밋을 고정하고 버전 변경·배포 전 수정·검증을 수행한다. | 없음 |
| 작업 브랜치 | 변경 사항을 검증한 뒤 `develop`으로 PR을 보낸다. | 없음 |

## 배포 흐름 (LIVD-459 파이프라인)

QA와 운영은 **일반 개발 흐름과 분리된 배포 트리거 브랜치**를 쓴다.

```
develop ─(배포하고 싶을 때)→ qa       →CI→ TestFlight internal (Dev/Debug, dev 서버)
develop ─(배포 범위 확정)→ release/<앱 버전> ─(검증 후 PR)→ main
                                                        →CI→ App Store 업로드 (Release, 운영) → 수동 심사 신청
```

- **`qa`**: develop에서 "지금 QA 올리자" 싶을 때 머지. 작업 브랜치 커밋마다 배포되는 폭탄을 피하기 위해 전용 브랜치로 둔다.
- **`main`**: 머지가 곧 릴리즈. push 시 App Store에 프로덕션 빌드를 업로드하되, 비가역인 심사 신청은 사람이 수동으로.
- **`release/*`**: 배포 준비 전용이며 push만으로 배포되지 않는다. 기존 CI 트리거는 변경하지 않는다.
- CI가 배포 후 빌드 번호(`YYYYMMDD.HHMM`)를 `[CI]` 커밋(author `github-actions[bot]`)으로 push하며, `[skip ci]`로 재트리거를 막는다.
- 빌드 번호 커밋은 `qa`/`main`에만 쌓인다. `develop → qa`, `release/* → main` 머지에서 `CFBundleVersion`이 충돌하면 **배포 대상 브랜치의 최신 빌드 번호를 유지**한다. `CFBundleVersion` 값 라인만 텍스트로 치환해 충돌 범위를 그 한 줄로 최소화했다.

## 릴리즈 브랜치 수명

[iOS 릴리즈 절차](rules/release.md)에 따라 배포할 `develop` 커밋에서 `release/<앱 버전>`을 분기한다. 검증 후 같은 브랜치에서 먼저 `main`으로, 이어서 `develop`으로 PR을 보낸다. 운영 빌드 업로드와 `develop` 재반영을 모두 확인한 뒤 원격과 로컬의 릴리즈 브랜치를 삭제한다.
