# Slashtype for iPhone and iPad

A keyboard with your own snippets: tap one, or type its `/keyword`, and its text is typed in any app.

- `Keyboard/` is the keyboard. It asks for no Full Access, so iOS gives it no network: it reads your snippets from a file the app wrote (an App Group) and types them.
- `App/` is the app: your snippets, turning the keyboard on, one purchase, and an optional connection to a [Slashtype](https://slashtype.co) library.
- `Shared/` holds the rules both follow (when a keyword expands, dates and other placeholders), tested in `Tests/`.

The project file is made from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen). Slashtype for Mac is at [founden-bot/slashtype](https://github.com/founden-bot/slashtype).
