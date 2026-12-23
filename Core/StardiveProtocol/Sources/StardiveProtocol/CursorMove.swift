/// Where a drawn cursor goes for an action, in screen points.
public struct CursorMove: Sendable, Equatable {
    /// Where a drag begins; nil when the cursor goes on from where it is.
    public var from: (x: Double, y: Double)?
    public var to: (x: Double, y: Double)

    /// Nil for an action without a place on the screen.
    public init?(_ action: Action, on screen: Observation) {
        guard screen.width > 0, screen.height > 0 else { return nil }
        let middle = (x: screen.width / 2, y: screen.height / 2)
        let reach = (x: screen.width / 4, y: screen.height / 5)
        switch action {
        case .tap(let index):
            guard let element = screen.element(index) else { return nil }
            to = (element.centerX, element.centerY)
        case .tapPoint(let x, let y):
            to = (x, y)
        case .drag(let x, let y, let toX, let toY):
            from = (x, y)
            to = (toX, toY)
        case .home:
            to = (middle.x, screen.height - 8)
        case .swipe(let direction):
            let dx = direction == .left ? -reach.x : direction == .right ? reach.x : 0
            let dy = direction == .up ? -reach.y : direction == .down ? reach.y : 0
            from = (middle.x - dx, middle.y - dy)
            to = (middle.x + dx, middle.y + dy)
        default:
            return nil
        }
    }

    public static func == (a: Self, b: Self) -> Bool {
        a.to == b.to && a.from?.x == b.from?.x && a.from?.y == b.from?.y
    }
}
