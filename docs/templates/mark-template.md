# MARK 템플릿

## Purpose
- 이 저장소에서 Swift 파일의 `MARK` 주석을 일관되게 작성하기 위한 템플릿이다.
- 파일 종류별로 사용할 `MARK` 이름과 권장 순서를 고정한다.

## Common Rules
- 섹션은 `// MARK: - 섹션명`, 최상위 타입은 `// MARK: - 타입명`으로 표시한다. 주석의 위아래에 빈 줄을 하나씩 둔다.
- 최상위 타입의 표시 기준은 [Swift 코드 컨벤션](../rules/code-convention.md#mark)을 따른다.
- 같은 역할에는 같은 `MARK` 이름만 쓴다.
- 섹션명은 허용 목록을 따른다.
- 여러 선언을 담는 명사형 `MARK` 섹션명은 복수형을 사용한다.
- 단일 개념이나 역할을 나타내는 `MARK` 섹션명은 단수형을 허용한다.
- 템플릿 허용 목록 기준으로 필요한 `MARK` 섹션이 2개 이하면 `MARK` 주석을 생략할 수 있다.
- 내부 구현 메서드는 타입 본문보다 `private extension`에 모은다.
- `private extension` 안의 메서드는 `private func` 대신 `func`로 선언한다.

## View File
- 허용 `MARK`: `Properties`, `Initializer`, `Body`, `Computed Properties`, `UIComponents`, `Helpers`, `Constants`, `Literals`, `Preview`
- 권장 순서: `Properties` -> `Initializer` -> `Body` -> `Computed Properties` -> `UIComponents` -> `Helpers` -> `Constants` -> `Literals` -> `Preview`
- SwiftUI `View`를 반환하는 계산 프로퍼티는 보조 UI 조합으로 보고 `UIComponents`에 둔다.
- 순수 값 계산 프로퍼티는 `Computed Properties`에 둔다.

```swift
struct ExampleView: View {

    // MARK: - Properties

    // MARK: - Initializer

    // MARK: - Body
}

// MARK: - Computed Properties

private extension ExampleView {}

// MARK: - UIComponents

private extension ExampleView {}

// MARK: - Helpers

private extension ExampleView {}

// MARK: - Constants

private extension ExampleView {
    enum Constants {
        static let cornerRadius: CGFloat = 12
    }
}

// MARK: - Literals

private extension ExampleView {
    enum Literals {
        static let title = "타이틀"
    }
}

// MARK: - Preview

#Preview {}
```

## Store File
- 허용 `MARK`: `State`, `Intent`, `Store`, `Public Interface`, `Helpers`
- 권장 순서: `State` -> `Intent` -> `Store` -> `Public Interface` -> `Helpers`

```swift
// MARK: - State

struct ExampleState {}

// MARK: - Intent

enum ExampleIntent {}

// MARK: - Store

final class ExampleStore: ObservableObject {

    // MARK: - Public Interface
}

// MARK: - Helpers

private extension ExampleStore {}
```

## Assembler File
- 허용 `MARK`: `Repository Registration`, `Network Registration`, `Service Registration`, `Storage Registration`
- 필요한 등록 섹션만 쓴다.

```swift
public struct ExampleAssembler: DependencyAssembler {
    public func assemble(to container: any DependencyContainer) {
        registerService(to: container)
        registerRepository(to: container)
    }
}

// MARK: - Repository Registration

private extension ExampleAssembler {}

// MARK: - Service Registration

private extension ExampleAssembler {}
```

## Disallowed Names
- `Private`
- `Helper`
- `Helper Method`
- `Private Methods`
- `UI Components`
- `Public Methods`
