# LocoKit2

This branch is [LocoKit2](https://github.com/sobri909/LocoKit2) without its HealthKit support, for apps that
don't use Health data. Everything else follows upstream, the health columns in the database schema included.

A ground up rebuild of LocoKit, providing a modern Swift framework for timeline data recording and processing.

## Features

- Modern Swift concurrency with actors and async/await
- Efficient timeline recording and processing
- Place detection and management
- Activity type classification
- Database import/export system ([documentation](docs/export/README.md))

## Requirements

- iOS 17.0+
- Swift 6.0+
- Xcode 15.0+

## License

Mozilla Public License Version 2.0. See the [LICENSE](LICENSE) file for details.