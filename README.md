# Slashtype for iPhone and iPad

A keyboard with your own snippets: tap one, or type its `/keyword`, and its text is typed in any app.

- **Live on Google Workspace Marketplace (Gmail Add-on):** [Slashtype for Gmail](https://workspace.google.com/marketplace/app/slashtype_text_expander_and_canned_respo/531809974917) — 1-click canned responses in Gmail web & mobile, **compose-only permission (cannot read your mail)**, 20 free snippets with your Google account, synced to Mac, Windows & phones ([slashtype.co/gmail](https://slashtype.co/gmail?utm_source=github-mobile-readme)).

**Get it:** [App Store](https://apps.apple.com/app/id6850892977), free for 10 snippets. It also uses the library of Slashtype for [Mac](https://slashtype.co), [Windows](https://slashtype.co/windows) and [Android](https://slashtype.co/android), all of its snippets, at no extra cost: [one text expander for Mac, Windows, iPhone and Android](https://slashtype.co/text-expander-mac-windows-iphone?utm_source=github-slashtype-ios).

- `Keyboard/` is the keyboard. It asks for no Full Access, so iOS gives it no network: it reads your snippets from a file the app wrote (an App Group) and types them.
- `Safari/` is the part that works on web pages (a Safari web extension), so a keyword typed with any keyboard becomes its text there. Its page script and rules are the ones of Slashtype's [browser extension](https://github.com/founden-bot/slashtype-browser-extension): change them there, then run `scripts/safari.py <its folder>`. The app hands it the snippets on the phone (`SafariHandler.swift`); it asks no server for anything. `Safari/check.mjs` tries it in Safari's engine in seconds, `testS_Safari` in Safari itself.
- `App/` is the app: your snippets and their folders, turning the keyboard on, one purchase, and an optional connection to a [Slashtype](https://slashtype.co) library. Whether Return follows a snippet, and its folder, are kept on the phone; the library does not know them.
- `Resources/Answers.json` holds eight ready replies for people who sell things online, in six languages: the first screen offers them until they are added.
- `Resources/Occasions.json` holds ready wishes for New Year, Lunar New Year, Ramadan and Eid, each with the days it is offered on: the first screen shows them at their time of year (`App/Occasion.swift`), and `slashtype://wishes` opens them. A new occasion is a new entry there.
- `Shared/` holds the rules both follow (when a keyword expands, dates and other placeholders), tested in `Tests/`.

The project file is made from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen). Slashtype for Mac is at [founden-bot/slashtype](https://github.com/founden-bot/slashtype).

## Reading a reply before typing it (1.4)

Touch and hold a keyboard card to read the full saved text. Scroll to the end and close with the X. A normal tap types the reply. VoiceOver also offers Preview. Text size follows the device, with fewer cards across at large sizes. At the largest sizes in landscape, only the card is sized to fit the space above the keys. The reader keeps the full text size.

The keyboard walks `testReadBeforeTyping`, `testReadLongReply` and `testReadLandscape` cover a draft already on screen, a card set to press Return, a multi-line Traditional Chinese reply and a phone turned sideways. In Simulator, also use Settings to try the largest accessibility text size and dark appearance.

## Making a version

1. Raise `MARKETING_VERSION` in `project.yml` for a version people will see. The build number is the workflow's run number.
2. Run the `build` workflow (`.github/workflows/build.yml`). `app` makes `Slashtype.ipa`; `iphone` and `ipad` name the tests to run there (`rules` for the typing and blank rules, `computer` for the library copy rules and selection screen, `reusable` for turning a reply into `[blanks]` and filling it safely across interruptions, the names in `UITests/WalkTests.swift` for the walks). Everything it makes is on the release `build-<run number>`: the app, and the pictures of every screen. `testD_Settings` asks slashtype.co for a real code, so it needs the internet: a picture `stuck-copy-and-continue` that says "Not connected" means that machine's simulator had none (25 Dec 2026, build 31; the same test passed on another machine). Run that test again on its own.
3. The workflow's `pictures` input makes the App Store pictures in every language it names (`scripts/pictures.sh`, invented people of `store/samples.json`; about eight minutes a language) and puts them on the build's release. `scripts/store-pictures.sh <folder> build-25 build-26 ...` fetches them, sets the headlines of `store/headlines.json` above them and names the languages still missing.
4. The app is signed when it is uploaded. `store/asc.py` keeps the store page, step by step or as one `update <version> <build> <folder of pictures>`. The words are in `store/listing.json` and `store/whats-new.json`, what App Review is told in `store/review-notes.txt`. From 1.4, use the versioned pair `store/whats-new-1.4.json` and `store/review-notes-1.4.txt` for each release. The version in App Store Connect selects the files. `store/asc.py line` sets the store page's first line for the time of year (`store/seasons.json`), `store/events/` holds the cards for holidays, `store/numbers.py` reads who saw the app and `store/places.py` where it stands in search. `store/sellers.py` keeps a second page of its own address for people who sell things from their iPhone (its words and invented answers are in `store/sellers.json`): the workflow's `pictures` input makes its pictures when a group begins with `sellers`, and Apple reviews it apart from any version. `store/codes.py` makes free codes for the full version, one offer for each place that gives them away; the codes themselves never come into this repository. `store/asc.py price <from> <to>` makes the full version free everywhere for a few days, and Apple returns to the usual prices by itself; the line for those days stands in `store/seasons.json`.

## Languages

29. `Resources/Strings/<language>.lproj` holds the app's and the keyboard's words, `Shared/Alphabet.swift` the letters on the keys and `App/Keywords.swift` the suggested keywords where people have other letters than Latin ones.


## Copying existing snippets to a computer (1.4)

Use on a Mac or PC connects a library and lets the person pick local snippets. New snippets written while connected already go into that library. Copying an older one leaves the original and its keyboard settings on the device. Only the name, text and keyword are copied. The app reads the library again before copying, skips occupied keywords including team replies, and stops when the library is full. A later attempt offers only what still needs copying. The existing read-and-add key cannot change a reply on another device.

For a release check, save a new shortcut while disconnected. Pick that and one starter, leaving the others unchecked. Connect the same library to the desktop browser extension and type both keywords in a draft. Check that the unselected texts stayed local, that the two copies cannot be added twice after relaunch, and that disconnecting preserves the phone originals. Use a disposable test account. Never keep a screenshot of a code or a real library.

## Reusable customer replies with `[blanks]` (1.4)

Paste or write a reply in the editor and tap **Turn a detail into a blank** to replace per-customer words or phrases (such as a customer's name, order number, or pickup time) with `[blanks]`. Saved templates always stay blank and never auto-send with Return. Tapping a snippet with blanks in the app opens a per-customer fill sheet (`FillReplyView`), and tapping or typing its keyword on the Slashtype keyboard asks for each blank inline in the keyboard bar (`BlankFillSession`) before inserting the finished reply. Customer values live only in volatile memory and are cleared immediately on copy, insert, cancel, app backgrounding, keyboard hide, or switching fields so a previous customer's details never carry over after an interruption.

## Sharing a few replies with a coworker (1.5)

Open the three dots in the app, choose **Share replies**, and pick the local replies you want to send. Read the selected text before sending. Anyone who gets the file can read it. The recipient opens the file in the app or chooses **Import replies**, reviews the contents and selects what to keep on their device. Existing local and connected keywords are protected. Each person has their own storage and free allowance. Files are snapshots. Later edits stay on their original device.

The website's [pack editor](https://slashtype.co/share) and [import review](https://slashtype.co/import-snippets) also understand these files. The UTF-8 JSON document has format `co.slashtype.replies`, version 1 and a `snippets` array. The sender includes only each keyword, name and text. A receiver creates new local IDs and ignores extra fields, including keyboard actions, folder, connection and purchase settings. Maximum size is 1,000,000 bytes and 1,000 replies. The in-app picker can also read a plain array of these fields from a Slashtype JSON export.

The rules suite includes ReplyFileTests. After a simulator build for testing in `build/derived`, run `scripts/exchange.sh` (or `scripts/exchange.sh iPad-Pro-13-inch-M4-8GB 26-5`). It creates and removes a disposable simulator, sends three invented replies using Save to Files, inspects the actual document, tries to add too many in a different library, saves two and types one with the keyboard. Run ShopTests separately on a simulator with working StoreKit tests to verify purchase and refund.

## Reading store results

Run `python3 store/numbers.py 7` for the latest seven dates available in each daily report. The newest processing date replaces earlier figures for the same day. First downloads, redownloads, zero-price transactions, positive-sales transactions and refunds are separate. Missing days have no result yet. Use App Store Connect Analytics to check the SharedReplies campaign separately. The same link is included in share messages wherever the receiving app supports a message. The file itself contains no link or tracking data. Use the company's own book for revenue. Run `python3 store/test_numbers.py` for offline checks.
