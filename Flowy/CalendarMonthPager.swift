import SwiftUI
import UIKit

/// UIKit owns the drag offset, so moving a finger doesn't rebuild the calendar.
struct CalendarMonthPager<Page: View>: UIViewControllerRepresentable {
    @Binding var selection: Date
    let calendar: Calendar
    let reduceMotion: Bool
    @ViewBuilder let page: (Date) -> Page

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let controller = UIPageViewController(
            transitionStyle: .scroll,
            navigationOrientation: .horizontal,
            options: [.interPageSpacing: 0]
        )
        controller.view.backgroundColor = .clear
        controller.view.clipsToBounds = true
        controller.dataSource = context.coordinator
        controller.delegate = context.coordinator
        let initialMonth = context.coordinator.startOfMonth(selection)
        context.coordinator.requestedMonth = initialMonth
        controller.setViewControllers(
            [context.coordinator.controller(for: initialMonth)],
            direction: .forward, animated: false
        )
        return controller
    }

    func updateUIViewController(_ controller: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        let animated = !reduceMotion && context.transaction.animation != nil
        context.coordinator.update(controller, animated: animated)
    }

    static func dismantleUIViewController(_ controller: UIPageViewController, coordinator: Coordinator) {
        controller.dataSource = nil
        controller.delegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: CalendarMonthPager
        var requestedMonth: Date?
        private var pages: [Date: CalendarPageController<Page>] = [:]
        private var isTransitioning = false
        private var queuedMonth: Date?
        private var queuedAnimation = false

        init(parent: CalendarMonthPager) {
            self.parent = parent
        }

        func startOfMonth(_ date: Date) -> Date {
            parent.calendar.dateInterval(of: .month, for: date)?.start ?? date
        }

        fileprivate func controller(for date: Date) -> CalendarPageController<Page> {
            let month = startOfMonth(date)
            if let cached = pages[month] { return cached }
            let controller = CalendarPageController(month: month, content: parent.page(month))
            pages[month] = controller
            return controller
        }

        func update(_ controller: UIPageViewController, animated: Bool) {
            if !isTransitioning { refreshPages() }
            let target = startOfMonth(parent.selection)
            guard target != requestedMonth else { return }
            requestedMonth = target

            if isTransitioning {
                // An arrow or Today tap during a drag is applied after it settles.
                queuedMonth = target
                queuedAnimation = animated
            } else {
                show(target, in: controller, animated: animated)
            }
        }

        private func show(_ target: Date, in controller: UIPageViewController, animated: Bool) {
            guard let current = controller.viewControllers?.first as? CalendarPageController<Page>,
                  current.month != target else { return }
            isTransitioning = true
            controller.setViewControllers(
                [self.controller(for: target)],
                direction: target > current.month ? .forward : .reverse,
                animated: animated
            ) { [weak self, weak controller] _ in
                guard let self, let controller else { return }
                self.isTransitioning = false
                self.finishTransition(in: controller)
            }
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                viewControllerBefore viewController: UIViewController) -> UIViewController? {
            adjacentController(to: viewController, offset: -1)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                viewControllerAfter viewController: UIViewController) -> UIViewController? {
            adjacentController(to: viewController, offset: 1)
        }

        private func adjacentController(to controller: UIViewController, offset: Int) -> UIViewController? {
            guard let page = controller as? CalendarPageController<Page>,
                  let date = parent.calendar.date(byAdding: .month, value: offset, to: page.month) else { return nil }
            return self.controller(for: date)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                willTransitionTo pendingViewControllers: [UIViewController]) {
            isTransitioning = true
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController],
                                transitionCompleted completed: Bool) {
            isTransitioning = false
            if completed, queuedMonth == nil,
               let visible = pageViewController.viewControllers?.first as? CalendarPageController<Page> {
                // Commit the new month only after the user's interactive transition.
                requestedMonth = visible.month
                withAnimation(.easeOut(duration: parent.reduceMotion ? 0 : 0.10)) {
                    parent.selection = visible.month
                }
            }
            finishTransition(in: pageViewController)
        }

        private func finishTransition(in controller: UIPageViewController) {
            if let target = queuedMonth {
                let animated = queuedAnimation
                queuedMonth = nil
                show(target, in: controller, animated: animated)
                if isTransitioning { return }
            }
            guard let current = controller.viewControllers?.first as? CalendarPageController<Page> else { return }
            let nearbyMonths = Set((-1...1).compactMap {
                parent.calendar.date(byAdding: .month, value: $0, to: current.month)
            })
            pages = pages.filter { nearbyMonths.contains($0.key) }
            refreshPages()
        }

        private func refreshPages() {
            for (month, controller) in pages {
                controller.rootView = parent.page(month)
            }
        }
    }
}

@MainActor
private final class CalendarPageController<Page: View>: UIHostingController<Page> {
    let month: Date

    init(month: Date, content: Page) {
        self.month = month
        super.init(rootView: content)
        safeAreaRegions = []
        view.backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Calendar pages are created in code")
    }
}
