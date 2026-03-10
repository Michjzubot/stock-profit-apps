# Stock Profit Apps

Open-source stock profit trackers for Apple platforms.

This repository contains two SwiftUI apps:

- `stock-profit-menubar`: a macOS menu bar app that tracks stock purchase entries and shows total profit directly in the menu bar.
- `stock-profit-widget-ios`: an iPhone and iPad app with a widget that shows the total profit as a minimal amount-only widget.

## Repository Layout

- `stock-profit-menubar/`
- `stock-profit-widget-ios/`

## Build

macOS:

```bash
xcodebuild -project stock-profit-menubar/stock-profit-menubar.xcodeproj -scheme StockProfitMenuBar -destination 'platform=macOS' build
```

iOS / iPadOS:

```bash
xcodebuild -project stock-profit-widget-ios/stock-profit-widget-ios.xcodeproj -scheme StockProfitWidgetIOS -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

Tests:

```bash
xcodebuild -project stock-profit-widget-ios/stock-profit-widget-ios.xcodeproj -scheme StockProfitWidgetIOS -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.2' CODE_SIGNING_ALLOWED=NO -only-testing:StockProfitWidgetIOSTests test
```

## Signing Notes

The Xcode projects in this repo use neutral bundle identifiers and do not pin a specific Apple development team.

For device builds you must:

1. Select your own Team in Xcode for all app, test, and widget targets.
2. For the iOS widget app, make sure the App Group capability matches your Team if Xcode asks you to recreate it.

## License

MIT. See `LICENSE`.
