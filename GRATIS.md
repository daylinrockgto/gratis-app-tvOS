# Gratis fork ledger

This file tracks how the Gratis app differs from upstream Swiftfin. Update it in the same commit as the change it describes.

## Base

| Item | Value |
| --- | --- |
| Upstream | `jellyfin/Swiftfin` |
| Base release | `1.7.1` |
| Base commit | `e1f78c656c02` |
| Forked on | `2026-12-02` |
| Xcode used upstream | 27.1 |
| Minimum tvOS | 26.1 |
| Minimum iOS and iPadOS | 18.6 |

## Upstream files changed

Add one row for each upstream file Gratis edits. New Gratis files do not need a row.

| File | Why |
| --- | --- |
| `.gitignore` | Ignores `CLAUDE.local.md` |
| `XcodeConfig/Shared.xcconfig` | Gratis bundle identifier and the empty `GRATIS_SERVER_URL` default. Release builds carry no server preset, whatever the ignored xcconfig says, so a store install asks for a server |
| `Swiftfin tvOS/Resources/Info.plist` | Display name Gratis, the `GratisServerURL` key and the `gratis` URL scheme in place of `swiftfin` and `jellyfin`. `ITSAppUsesNonExemptEncryption` is false, as in upstream's iPhone plist, decided for the first upload on 2026-12-05 Since 2026-12-16 `CFBundleName` is Gratis, not the product name Swiftfin, and the misspelt key `CFBundledisplayTitle` is gone. |
| `Swiftfin/Resources/Info.plist` | The `GratisServerURL` key, the `gratis` URL scheme and the Gratis lockup on the launch screen |
| `Shared/Views/SelectUserView/SelectUserView.swift` | Shows `GratisServerPresetView` when no server is stored. Gratis name in place of the Jellyfin logo. Since 2026-12-21, debug builds only: with `-GratisAutoQuickConnect YES`, a server with no users goes straight to sign in, where Quick Connect opens by itself, so an iPhone Simulator, which takes no touch here, can be signed in |
| `Shared/Views/ConnectToServerView/ConnectToServerView.swift` | Address field starts with the preset address |
| `Shared/ViewModels/UserSignInViewModel.swift` | A user name and password sign in goes through `GratisSignInError.clearing`, so a wrong password reads as plain words, not as "Response status code was unacceptable: 401." On upstream's "Duplicate user" alert, "Sign in" keeps the new token as "Replace" does. The server ends the device's earlier session for that user when it signs in again, so the stored token no longer works and upstream's "Sign in" landed on "Your sign-in has expired." |
| `Shared/Coordinators/Root/RootView.swift` | Gratis splash while the app starts |
| `Shared/App/SwiftfinApp+configure.swift` | One line calls `GratisLogLimits.apply()` before logging starts, so the log store keeps at most 7 days and about 20 MB (upstream's store kept 256 MB and two weeks). A store already over 20 MB is removed before it opens. Release builds, the TestFlight builds, keep no network request or response bodies. The store's handler is wrapped in `GratisRedactingLogHandler`, which replaces a token in a log line before it is kept |
| `Shared/Coordinators/Root/UserSessionRootView.swift` | Gratis splash while the session starts. When a user's session appears, a stored Auto quality is moved to Maximum, once for each user |
| `Shared/Extensions/Color.swift` | `jellyfinPurple` now resolves to acid, so every upstream default accent is acid |
| `Shared/Extensions/UIColor.swift` | Content drawn on a bright colour uses ink instead of black |
| `Shared/Components/ButtonStyles/BackportGlassButtonStyles.swift` | Disabled label on a prominent button stays ink. The default light label is unreadable on acid |
| `Shared/Views/UserSignInView.swift` | Debug builds open Quick Connect by themselves when launched with `-GratisAutoQuickConnect YES` The screen opens for a known user only when that user's sign-in has expired. It then shows one plain line, "Your sign-in has expired. Please sign in again.", and offers Quick Connect, which upstream hid for a known user. See `GratisSessionWatch`. |
| `Shared/Services/UserSession/UserSession.swift` | The signed-in client gets `GratisSessionWatch` as its delegate. A 401 on any signed-in request ends that user's sign-in, stops further requests for that user and opens the sign-in screen for that user. Timeouts, network errors and 5xx never sign out. Debug builds also read the launch switches in `GratisDebugSignIn`. A Release build compiles them out |
| `Shared/Components/ErrorView.swift` | The line under the icon comes from `GratisErrorText`: plain words for an ended sign-in, a server that cannot be reached and a server error, and the error's own text for anything else, up to three lines. Upstream showed the raw error in two |
| `Shared/Coordinators/Tabs/MainTabView.swift` | Debug builds open a named screen when launched with `-GratisDebugScreen <name>`. On Apple TV the Home tab is `TabItem.gratisHome`, which draws `GratisHomeContentGroupProvider` on ink in place of the stock provider The tabs pass through `GratisLibraryTabs`, which leaves out TV Shows when the user's server has no series. Upstream showed a "No Items" page there. Since 2026-12-21 the iPhone and iPad Home tab is `TabItem.gratisPhoneHome` (`Shared/Gratis/Home/GratisPhoneHomeTab.swift`). It was upstream's home with the background speed test. Since 2026-12-26 it is the Gratis home page, see The home page on iPhone and iPad. On iPad the tabs stay on top, as on the television apps. Upstream's side menu, which opened by itself when the iPad was turned, is off |
| `Shared/Services/SwiftfinDefaults.swift` | On Apple TV the tab layout defaults to tabs across the top, not the side menu. iPhone and iPad keep upstream's default. With the side menu tvOS holds focus on the menu for about ten seconds after launch. The side menu can still be chosen in Settings Sign out in the background is off by default, where upstream signs out after an hour. Picture quality defaults to Maximum where upstream starts on Auto, and a per user key records that a stored Auto was moved once. |
| `Shared/Extensions/JellyfinAPI/JellyfinClient.swift` | The name the app gives the server is Gratis and the platform, `Gratis tvOS` on Apple TV, where upstream sends Swiftfin. |
| `Shared/SwiftfinStore/SwiftinStore+UserState.swift` | Deleting a user from the app also asks the server to end that session. Upstream removes the user and leaves the token valid on the server. |
| `Shared/Resources/PrivacyInfo.xcprivacy` | States no tracking and no collected data, and adds the reason for reading system uptime, which two packages do. Since 2026-12-16 it also gives the disk space reason E174.1: the player library checks the free space of the disk it writes to (`fstatfs`) and ships no manifest of its own. |
| `Shared/Components/PosterHStackLibrarySection.swift` | A row's heading button reads `gratisRowHeadingsTakeFocus` from the environment and cannot take focus while it is false. It is true everywhere but the Apple TV home page. The row also hands its id to its cards as `gratisHomeRowID`, so the home page can tell apart two cards of one title in two rows. The row of cards is marked `.equatable()` (`GratisRowCards.swift`), so focus moving into or out of the row no longer builds every visible card again |
| `Shared/Components/PosterButton.swift` | One line on Apple TV: a card on the Gratis home page tells `GratisHomeFocusReturn` when it has focus and takes focus when asked. Cards anywhere else do nothing The card's soft shadow is `gratisCardShadow()`: on Apple TV a picture of the shadow drawn once and stretched under the card, in place of upstream's live shadow, which cost the render server one offscreen pass for every card on every frame. iPhone and iPad keep upstream's shadow |
| `Shared/Components/ContentGroupVStack.swift` | Two hooks in the stack of rows. It reads `gratisRowStaging` from the environment and, while that holds a limit, draws only that many rows counted from the top. It is `nil` everywhere but the Apple TV home page, and with no limit every row is drawn as upstream does. It also reports how many rows it has through the `GratisRowCountKey` preference, which only the Apple TV home page reads The row count is also written into `gratisRowStaging`, because a preference does not cross the focus scope the home page's rows sit in. The rows themselves are written there too, so the home page can find the card now in the place of one that left its row |
| `Shared/Components/PosterHStack.swift` | On the Apple TV home page a row of cards is told where focus goes when it comes back into the row, with `gratisFocusReturn`: the card focus left. Everywhere else it does nothing |
| `Shared/Views/ContentGroupView.swift` | On the Apple TV home page only, the page's scroll view sits inside the row package's `CollectionHStackFocusScope`, as a title's page already does upstream. Without it the rows' own rule for where focus lands is never asked, and focus coming back up into a scrolled row lands on the card nearest the heading. The scope has no safe area, so it fills the screen and the page inside is given the bottom safe area back. Every other page that uses this view is unchanged. Also: an error page, such as the retry line when the server cannot be reached, tries again when the app comes back to the front. Since 2026-12-26, on the iPhone and iPad home page only, pulling the page down calls `GratisHomeStore.expire()` first, so the server is asked for fresh rows, and the page's bar keeps its small form because the Gratis mark is in it |
| `Shared/Views/ItemView/ItemView.swift` | One line asks `GratisItemPageFocus.swift` to put focus on Play when a title's page shows its content. On Apple TV the page could open with focus on a genre chip. A second line, in debug builds only, records the Play button's label, start point and state every 100 ms for the first two seconds after the page opens (`GratisDebugPlaySamples.swift`), to check whether Play ever shows or starts from the beginning while the page loads its fresh copy Since 2026-12-18 one more line runs Auto's speed test in the background when the page appears (`GratisQualityCap.refreshInBackground()`). |
| `Shared/Views/AboutAppView.swift` | Gratis name, maker line and the credit to Jellyfin and Swiftfin. A Licenses row, on every platform, opens the player library and each library built into it with its license or required notice (`Shared/Gratis/Licences/`). Upstream's license link is iOS only and names Swiftfin's own license |
| `Shared/Views/AppSettingsView.swift` | Gratis name in place of the Jellyfin logo and the Swiftfin section title |
| `Shared/Views/SettingsView/SettingsView.swift` | Gratis name in place of the Jellyfin logo. An About row under Logs, so the credit and the version can be opened while signed in. Upstream only reaches About from the user picker |
| `Swiftfin tvOS/Components/SplitLoginWindowView.swift` | Gratis name in place of the Jellyfin logo on sign in and connect |
| `Swiftfin tvOS/Resources/Assets.xcassets/App Icon & Top Shelf Image.brandassets` | Gratis icon layers and Top Shelf images replace the upstream ones |
| `Translations/en.lproj/Localizable.strings` | Adds `inScene`, `inSceneMore`, `gratisCredits`, `skipIntro`, `skipRecap`, `skipCredits` and `continueWatching`, and `gratisSignInExpired`, `gratisServerUnreachable` and `gratisServerError` for an ended sign-in and a server that cannot be reached or fails. `gratisServerAddress` and `gratisServerAddressHint` for the server screen at first launch, and `gratisWrongUsernameOrPassword`. English strings name Gratis where they named Swiftfin or the Jellyfin server. Since 2026-12-18 also `gratisAdjustingQuality`, the note Smart Maximum shows when it lowers the quality. Since 2026-12-21 `gratisBitrateAutoDescription` and `gratisBitrateMaxDescription`, new keys, so other languages keep upstream's text for upstream's keys. Since 2026-12-26 `gratisMyMedia`, `gratisRequest`, `gratisRequestQuestion`, `gratisRequestSent` and `gratisRequestFailed` for the iPhone and iPad home page. |
| `Shared/Components/BaseItemDtoPosterLabel.swift` | On the iPhone and iPad home page a card's two lines are drawn by `GratisPhoneCardLabel`, as on Android TV. Everywhere else upstream's label is drawn |
| `Shared/Components/PosterIndicators/PosterIndicatorsOverlay.swift` | On the iPhone and iPad home page a card's marks are drawn by `GratisPhoneCardMarks`, as on Android TV. Everywhere else upstream's marks are drawn |
| `Translations/*.lproj/Localizable.strings`, 44 languages | In the 17 strings the app still uses that named the app, Swiftfin and Jellyfin in Latin letters are replaced by Gratis, as the English strings already do. Nothing else in a translation is changed. A name written in another script is not caught |
| `Shared/Objects/Libraries/UserViewLibrary.swift` | A library tile of the Media tab asks `GratisLibraryTile` for its picture and draws it filled and cropped, in the grid and in the list. Upstream's own random pick is removed. It took portrait posters and the tile pulled them wide. The title is left off whenever the picture is the library's own art The tile's shadow is `gratisCardShadow()`, as on a card |
| `Shared/Extensions/JellyfinAPI/ChapterInfo.swift` | The time under a chapter card is drawn in the accent, not system blue |
| `Shared/Logging/Logging.swift`, `Shared/Logging/NetworkLogger.swift` | The logger's label and the redacted text, both shown on the Logs screen, name Gratis The network logger is also given `GratisLogPrivacy`'s headers, query items and field to redact, so no access token is stored. |
| `Swiftfin.xcodeproj/project.pbxproj` | The Apple TV app's version on main is 1.1 and its build 12 (since 2026-12-24). Upstream's 1.4.1 and 70 meant nothing for Gratis. Build 1 went to TestFlight on 2026-12-05, build 2 on 2026-12-08, build 3 on 2026-12-10, build 4 on 2026-12-11, build 5 on 2026-12-14, build 6 on 2026-12-15, build 7 on 2026-12-16 and build 8 on 2026-12-17. Build 9, version 1.0, went up from `release/1.0` on 2026-12-18 for App Review, and build 10 is held for a 1.0 fix. Build 11, version 1.1, went to TestFlight internal testing only on 2026-12-21. Build 12, version 1.1, went to TestFlight internal testing only on 2026-12-24 with the fix for the freeze after a step down reload. The build number goes up by one for each upload. The player package MPVUI is Gratis's public fork, `https://github.com/daylinrockgto/gratis-mpvui` at exactly `0.10.0-gratis-lgpl.1`: MPVUI 0.10.0 built without GPL parts (mpv `-Dgpl=false`, FFmpeg without `--enable-gpl`, Samba or GnuTLS, on Apple's TLS), not LePips/MPVUI. SwiftPM downloads the framework from that tag's GitHub release, which also holds the source of every LGPL library in it |
| `Swiftfin.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` | MPVUI is pinned to the fork `gratis-mpvui` at `0.10.0-gratis-lgpl.1` in place of LePips/MPVUI 0.10.0 |
| `README.md` | Replaced. A short page that says what Gratis is, that it is a fork of Swiftfin, and where the licence is. Upstream's page offered Swiftfin's App Store and TestFlight links |
| `Swiftfin tvOS/Components/ColorPicker/ColorPickerDefaults.swift` | The default accent option is titled Gratis |
| `Swiftfin tvOS/Resources/Assets.xcassets/AppIcons` | Removed. Upstream alternate icons, not used on tvOS |
| `Shared/Resources/Assets.xcassets/jellyfin-blob-blue.imageset` | Removed. Nothing shows the Jellyfin logo now |
| `Shared/Strings/Strings.swift` | Regenerated by the build from the strings file |
| `Shared/Objects/MediaPlayerManager/MediaSegment.swift` | Which segment types offer Skip comes from `GratisPlayback`, so recaps offer it too |
| `Shared/Objects/MediaPlayerManager/MediaSegmentObserver.swift` | Owns a `GratisSkipController`. The Skip button shows only while the controller offers it and is titled for the segment. After the seek, Skip asks `GratisPlayback.resumeAfterSkip`, so Skip pressed during a pause carries on playing |
| `Shared/Views/VideoPlayer/Container/VideoPlayer+ViewState.swift` | Adds `restoreDismissedOverlayActions()` and tells Gratis when the controls hide, so the Skip button can come up. On tvOS a pause inside a segment keeps the Skip button among the visible elements while the controls are up, Gratis looks after its focus through `gratisUpdateSkipFocus`, and Skip pressed above the controls hides them |
| `Shared/Views/VideoPlayer/Container/VideoPlayer+Container.swift` | Select, Play/Pause and a touch tell Gratis about the press so the Skip button returns. With the controls hidden, the first Play/Pause press pauses, when `GratisPlayback.playPausePausesWithControlsHidden` says so. Debug builds on tvOS get `gratisDebugPress` and `gratisDebugTouch` for the headless Simulator, and the debug Select finds the Skip button by its Gratis focus name. `gratisJump` takes a Left or Right press handed on by a focused Skip button. The player tells `GratisPlayerFocusGuard` when it appears and when it leaves, and offers the guard's resting view as its preferred focus when nothing else can take focus. On tvOS it tells `GratisPlayerTouch` when the player appears and leaves, so swipes work in the player and it opens with focus on the progress bar |
| `Swiftfin tvOS/Views/VideoPlayer/PlaybackControls/Components/PlaybackControls+PressHandling.swift` | Arrow presses tell Gratis about the press so the Skip button returns. While the picture plays, Left and Right jump even with the Skip button up, when `GratisPlayback.arrowsJumpWithSkipUp` says so. With the button focused, Left jumps as the press goes down. A debug launch flag hands Up and Down to the focus engine untouched, which is how a swipe arrives |
| `Swiftfin tvOS/Views/VideoPlayer/PlaybackControls/Components/PlaybackProgress.swift` | The progress bar's focus area reaches `GratisPlayback.progressFocusOutset` above and below what is drawn. When a pan on the bar ends, Gratis is told, so a twitch of the thumb does not leave the buttons hidden |
| `Swiftfin tvOS/Components/SliderContainer/SliderInteractionModifier.swift` | The view that takes focus for a slider can be taller than the slider, by the `gratisSliderFocusOutset` environment value. Zero everywhere but the player's progress bar |
| `Swiftfin tvOS/Components/SliderContainer/UISliderContainer.swift` | A pan starts a scrub only when it is `GratisPlayback.scrubSidewaysRatio` times more sideways than up or down. Upstream took any pan that leaned sideways |
| `Shared/Views/VideoPlayer/Components/VideoPlayer+OverlayActions.swift` | The focused Skip button is ink on acid. The view takes `gratisIsAboveControls` for the copy drawn above the Apple TV controls during a pause. Only one copy draws the button at a time and each has its own focus name. While the picture plays, Left and Right on the focused button are handed to the player as a jump and the button stays |
| `Swiftfin/Views/VideoPlayer/PlaybackControls/PlaybackControls.swift` | Draws `GratisInScene`, the list of who is on screen, under the title while the controls are up, on iPhone and iPad |
| `Swiftfin tvOS/Views/VideoPlayer/PlaybackControls/PlaybackControls.swift` | Draws the copy of the Skip button that sits above the controls during a pause inside an intro, a recap or credits, and tells Gratis when such a pause starts, so the full controls come up if only the progress bar was showing. Since 2026-12-26 it also draws `GratisInScene`, the list of who is on screen, at the top left |
| `Shared/Objects/MediaPlayerManager/MediaPlaybackPreferences.swift` | The subtitle track is the server's choice. The Apple TV caption settings do not replace it |
| `Shared/Objects/MediaPlayerManager/MediaPlaybackConfiguration.swift` | The next episode does not inherit the previous episode's subtitle track |
| `Shared/Objects/MediaPlayerManager/Players/MPVMediaPlayer.swift` | The MPV player takes its extra options from `GratisPlayback.mpvOptions`. It also sets `isWaitingForDisplay` while tvOS switches display mode, which it asks `GratisDisplaySwitch` about. When it is handed a title, before the file opens, it asks `GratisDisplayRequestFirst` to make the display request from the frame rate the server reports for the video stream, and when it stops for good it lets that request be taken back if the player never made its own. When it has a title's media information it starts `GratisDisplayRequestAgain`, which reads the player's frame rate and makes tvOS look at the display request again when the player's own requests drifted and tvOS acted on none, and it tells it when the title is let go. On each load it calls `GratisAudioChannels.follow`, which asks tvOS for the track's channel count when MPV decodes the sound itself. In debug builds each change of the subtitle text on screen is handed to `GratisDebugSubtitleLog`. Subtitles Off hides the selected track with `GratisSubtitleHide` instead of dropping it, and On shows it again, so the line due is on screen at once. Each load starts with both subtitle roles shown Since 2026-12-18 (Smart Maximum) one line passes the cache's input rate to `GratisSmartMaximum` as the throughput. Since 2026-12-21 the load asks `GratisTranscodeStart.source` what to open (a copy of the transcode's playlist that starts at the resume point, or the server's address), the duration adds where that copy starts, and a seek to before its start asks the session to load the stream again there. Since 2026-12-22 the same line also passes the cache's end and bytes, and the load tells `GratisSmartMaximum` where the copy starts and how long its first segments play, for the step down checked during the reload. Since 2026-12-23 it can stop a stream and wait for the next one with the TV's display mode kept (`gratisStopForNextStream`, see `GratisReloadHandover.swift`), and stops waiting as it loads. |
| `Shared/Objects/PagingLibrary/PagingLibraryView/PagingLibraryView.swift` | On Apple TV every card but the first gets `gratisReleasesInitialFocus`, so any card with focus ends the grid's wait for its first card and the filter column turns on. Entering Movies from the tab bar lands on the third card, and upstream kept the column out of reach until the first card had had focus |
| `Shared/Objects/PlaybackBitrate/PlaybackBitrate.swift` | Maximum is listed before Auto. A list opens with focus on its first entry, so a stray Select picks Maximum |
| `Shared/Views/ItemContentGroupView/ItemContentGroupProvider.swift` | A quality picked on a title's page is saved as the setting |
| `Shared/Views/VideoPlayer/Components/Toolbar/ActionButtons/PlaybackSettingsActionButton.swift` | A quality picked in the player is saved as the setting |
| `Shared/Views/VideoPlayer/Components/Toolbar/ActionButtons/SubtitleActionButton.swift` | A subtitle track picked in the player's menu turns subtitles on |
| `Shared/Views/VideoPlayer/Components/MPVVideoPlayerView.swift` | The subtitle lines are told how much room the controls need, through `GratisSubtitleLift` |
| `Shared/Views/VideoPlayer/Components/TextSubtitleOverlay.swift` | The subtitle lines take their margins from Gratis while the controls are up |
| `Shared/Views/ItemView/Components/ActionButtons/ItemActionButtons.swift` | One guard at the top of `isAvailable` asks `GratisItemManagement.swift` whether the app offers the action at all. On Apple TV that removes Refresh metadata, Subtitles (the search that downloads a subtitle file to the server) and Delete from a title's menu and bar, for every account |
| `Shared/Coordinators/Navigation/NavigationRoute/NavigationRoute+Settings.swift` | The two action button pickers in Settings list `GratisItemManagement.offered`, so an action the Apple TV app does not offer cannot be picked |
| `Shared/Views/SettingsView/CustomizeSettings/Components/ItemSection.swift` | The two pickers read and write the stored choice through `GratisItemManagement.offered(_:)`. A choice stored by an earlier build still holds the removed actions, and they are not shown or kept |
| `Shared/Objects/PagingLibrary/PagingLibraryViewModel.swift` | A refresh in the background, such as the one a server scan's library change starts, asks for every row already loaded as one page. Upstream reloaded only the first page, so a grid scrolled past it was cut back under the focused card, focus jumped and paging stopped. See Grid paging after a library change |
| `Shared/Objects/MediaPlayerManager/MediaPlayerItem/MediaPlayerItemResolver.swift` | Smart Maximum (2026-12-18). The cap sent to the server comes from `GratisQualityCap.maxBitrate`: the setting, or Auto's kept speed test, lowered to a live ceiling learned from rebuffering. Upstream's Auto test (one request of the chosen size at Play) is replaced. One more line passes the stream address through `GratisStreamCheck.route`, which logs the kind of stream and, in debug builds only, can send the stream through a test relay. Since 2026-12-21, for the MPV player only, one call to `GratisTranscodeStart.prepare` before the item is made, so a transcode started past the beginning starts on the server once. |
| `Shared/Objects/MediaPlayerManager/MediaSession.swift` | Smart Maximum (2026-12-18). The session owns a `GratisSmartMaximum`, tells it when a stream loads, when a seek starts and every playback state, and has `gratisStepDown()`: the same resolve at the current position as a quality pick in the player, without changing the setting. Since 2026-12-21 also `gratisReload(at:)`, the same resolve at a given position, for a seek to before the start of `GratisTranscodeStart`'s copy. Since 2026-12-23 MPV is stopped between two streams through `gratisStopForNextStream`, at once in a step down, and `gratisStepDown()` also works while the stream it replaces is still held back. Since 2026-12-24 one line in `tearDown` tells `GratisSmartMaximum` when the session stops or fails, so a hold's limit, a held start's timer and the note end with it. |
| `Shared/Objects/MediaPlayerManager/Players/AVMediaPlayer.swift` | Smart Maximum (2026-12-18). One line hands each new `AVPlayerItem` to `GratisSmartMaximum`, which watches its stall notification, `isPlaybackLikelyToKeepUp` and access log. |
| `Shared/Views/VideoPlayer/VideoPlayer.swift` | Smart Maximum (2026-12-18). When it lowers the quality the player shows the toast "Adjusting picture quality to keep playback smooth". Since 2026-12-21 it stays up until the new stream plays, 20 s at most. Since 2026-12-23 a second step shows it again for its own 20 s. |
| `Shared/Objects/ToastProxy.swift` | Smart Maximum (2026-12-21). `present` takes an optional time to stay up, so the step down note can outlast upstream's 2 s. Without it nothing changes. |
| `Shared/Objects/MediaPlayerType/MediaPlayerType+MPV.swift` | Smart Maximum (2026-12-21). The MPV transcoding profile takes its HEVC and H.264 order from `GratisTranscodeCodecs.mpv`: HEVC first, so a transcode played by MPV is HEVC, and H.264 as the fallback. Approved in the review of 2026-12-18. Debug builds launched with `-GratisDebugH264First YES` put H.264 first, to compare start times. |
| `Shared/Views/SettingsView/PlaybackQualitySettingsView.swift` | Smart Maximum (2026-12-18). The Auto test size picker is not shown: Auto's test now has a fixed size (500 KB, then 8 MB timed). Since 2026-12-21 the Learn more text for Auto and Maximum is `gratisBitrateAutoDescription` and `gratisBitrateMaxDescription`, which say in plain words what they now do. |
| `Swiftfin.xcodeproj/project.pbxproj` | The project level Release configuration reads `XcodeConfig/Shared.xcconfig`, as the project level Debug configuration does. The iPhone and iPad Release configuration no longer sets upstream's bundle identifier. Both iPhone and iPad configurations name `AppIcon` as the app icon and list no alternate icons. The Apple TV app's version is 1.0 and its build 1. Upstream's 1.4.1 and 70 meant nothing for Gratis. Daylin can pick another number before the first upload |
| `Swiftfin/Resources/AppIcons` | Removed. Upstream's six app icons |
| `Swiftfin/Resources/Assets.xcassets` | Upstream's six `AppIcon-dark` image sets are removed. The Gratis `AppIcon`, the ink `LaunchScreenBackground` colour and `gratis-lockup-light` are added |
| `Swiftfin/App/SwiftfinSpotlight.swift` | The Spotlight entry is titled Gratis |
| `Swiftfin/Views/JellyfinWebView.swift` | With no server name the page is titled Gratis |
| `Shared/Services/DeepLink.swift` | One line hands the link to `GratisDeepLink`, so a `gratis` link is read on iPhone and iPad. Apple TV gets the link unchanged |

## Grid paging after a library change

When the server scans and finds new or changed files it sends `LibraryChanged`, and every open grid refreshes in the background. Upstream's refresh loaded the first page again and replaced the grid with it. On 2026-12-14 a server scan during a walk of the Movies grid on the Apple TV cut the grid back to its first 50 films while focus was deep in it, and the walk stopped at Busboys, the 50th, with no further page asked for.

Gratis's hook in `PagingLibraryViewModel` makes a background refresh ask for every row already loaded, from the start, as one page, and swap them in at once. The grid keeps its length, the focused card stays where it was if the server still has it, and paging carries on from the end. A refresh the viewer starts, or a change of filter or sort, still starts again from the first page. There is no cap, so a grid scrolled through 1,000 films asks for 1,000 rows in one request after a scan.

A debug build on tvOS sends the same change with `gratis.debug.libraryChanged` (`Shared/Gratis/Debug/GratisDebugLibrary.swift`), so the check needs no change on the server.

## Gratis features

List each finished feature with the milestone it belongs to.

| Feature | Milestone | State |
| --- | --- | --- |
| Clean upstream build runs in the tvOS Simulator | M1 | Builds and runs on Xcode 27.2 in the Apple TV 4K (4th generation) simulator. Build command is in `CLAUDE.md` |
| Server preset. A fresh install connects to the address in `GRATIS_SERVER_URL` and opens sign in. If it cannot connect, the server screen opens with the address filled in | M3 | Done. Checked on a real Apple TV on 2026-12-02. A fresh install went straight to sign in with the Gratis server already selected, and sign in loaded the library. The unreachable server path was checked in the Simulator only |
| Display name Gratis, bundle identifier `com.daylinrockwood.gratis` and URL scheme `gratis` | M2 | Done. The app installs on a real Apple TV as Gratis, checked on 2026-12-02 |
| Acid accent by default with ink on anything drawn over acid | M2 | Checked in the Simulator on sign in, home, film and series pages, the TV shows library, search, settings and About |
| Maker line on the splash and in settings. Credit to Jellyfin and Swiftfin in About | M2 | Checked in the Simulator |
| App icon, Top Shelf image and the logo in place of the Jellyfin logo, generated from the source artwork | M2 | Icon and its layers checked on a real Apple TV on 2026-12-02. A screen capture on 2026-12-03 shows the icon first in the top row of the tvOS home screen. The Top Shelf image passed on 2026-12-04: with real presses the tvOS home screen reported focus on the Gratis icon and a capture shows the Gratis artwork across the top |
| Skip button for intros, recaps and credits. It shows for 8 seconds when the segment starts and returns on any remote press while the segment lasts | M4 | Works on a real Apple TV on 2026-12-03 with presses sent by the debug remote, read from the player's report and one screen capture. Passed on the Apple TV on 2026-12-04 with real remote presses. See Apple TV run on 2026-12-04 |
| Credits skip by themselves on an episode when another episode follows and the account has next episode autoplay on. Films and the last episode keep their credits and offer Skip | M4 | Works on a real Apple TV on 2026-12-03, read from the player's report. Not watched by a person |
| The subtitle track on every item is the one the server chooses for the account | M4 | Works on a real Apple TV on 2026-12-03, read from the player's report. A track changed or turned off during an episode did not carry over to the next one. Not watched by a person |
| Library playback survey, direct play against transcode | M4 | Done in the Simulator and on a real Apple TV on 2026-12-02 and again on 2026-12-03. See Playback notes. The device runs were read from the player's own report and from screen captures. Nobody watched or listened |
| MPV keeps one cached stretch of the file, so playback no longer freezes after Skip and a jump back | M4 | Fixed on a real Apple TV. On 2026-12-03 the build without the fix froze there in two of three tries and the build with the fix carried on in three of three. Read from the player's report |
| Play/Pause with the controls hidden pauses on the first press and brings the controls up. Upstream only brought the controls up | M4 | Works on a real Apple TV on 2026-12-03 with presses sent by the debug remote, read from the player's report and screen captures. Passed on the Apple TV on 2026-12-04 with real remote presses. See Apple TV run on 2026-12-04. See How Play/Pause behaves |
| A pause inside an intro, a recap or credits keeps the Skip button on screen with focus, above the controls when they are up. Select skips, carries on playing and hides the controls. Upstream hid the button behind the controls | M4 | Works on a real Apple TV on 2026-12-03 with presses sent by the debug remote, read from the player's report and screen captures. Passed on the Apple TV on 2026-12-04 with real remote presses. See Apple TV run on 2026-12-04. See How Skip behaves during a pause |
| Left and Right jump 15 seconds while the picture plays, also with the Skip button up and focused, and the button stays. Upstream gave the press to the button, which slid off the screen with no jump | M4 | Works in the Simulator on 2026-12-03 with real remote presses, read from the player's report. Found there the same evening, because the debug remote had skipped the focus engine and hidden it. Passed on the Apple TV on 2026-12-04 with real remote presses. See Apple TV run on 2026-12-04, on the build with the Left fix |
| Focus stays inside the player while it is up. With the controls hidden and no Skip button, focus rests on a view with nothing to see | M4 | Works in the Simulator on 2026-12-03 with real remote presses. Without it, focus could land on the page behind the player after a focused Skip button left. On the Apple TV on 2026-12-04, after the focused Skip button left, a real Select brought it back and a real Back closed the player, so both presses reached the player. Where focus rested in between was not read by itself there |
| A title's page opens with focus on Play. Upstream asks for that once, before the page has its content, and on Apple TV focus could land on a genre chip. Daylin decided on 2026-12-04 that it must be Play every time | M4 | Works on a real Apple TV on 2026-12-04. 33 title pages were opened from the home page with a real Select on a card, in three runs. In the last two runs focus was on Play at 1.6 seconds and at 4.8 seconds after Select on 22 of 22. In the first run it was on Play at about 5 seconds on 10 of 11, and one page had focus on nothing then. That run followed 2160p playback with the Apple TV short of memory, a capture of that page failed, and the same card opened on Play in the next run. Focus was never on a genre chip or any other control. tvOS focus engine as the app reports it, and screen captures of three pages showing Play lit |
| The MPV player reports the wait while tvOS switches display mode at the start of an item | M4 | Works on a real Apple TV on 2026-12-03, read from the player's report. It changes what the app knows, not how long the wait is. See Playback notes |
| In scene: while the controls are up, a list at the top left shows the actors on screen right now, with portrait and role. The names come from the X-Ray plugin on the server, `/XRay/Items/{mediaSourceId}`. A title the server has not read yet, or a server without the plugin, shows nothing. The list never takes focus | 1.1 | Works in the Simulator on 2026-12-26 on one film, seen in screen captures: four names, all four people in the scene. The presses came from the debug remote. Not run on a real Apple TV. On iPhone and iPad the list sits under the title and is smaller, smallest on a phone on its side. The same scene showed the same four names there on 2026-12-26, in the Simulator on an iPhone 18 Pro upright and on its side and on an iPad Pro 11-inch on its side. It stepped aside for the Info panel on the iPhone. Not run on a real iPhone or iPad |

| The Apple TV home page draws a banner of the server's spotlight titles, then Continue Watching, Next Up and the rows the Gratis server lists for the account, in the server's order. The banner card focus rests on plays its trailer with no sound. If the server's rows cannot be had, the stock home is drawn | M5 | Done. Closed on 2026-12-05. Every M5 check that a tool can run passed on the real Apple TV with real remote presses, the last of them on 2026-12-05 on the build that was merged. Nobody held a remote, watched the screen or listened. See Home page |
| The iPhone and iPad home page follows the Android TV app: banner with trailers, Continue Watching, Next Up, My Media, the server's rows and the request rows, made for touch | iOS 1.0 (3) | Checked in the iPhone 18 Pro and iPad Pro 11-inch Simulators on 2026-12-26, as the test account, from screen captures: every row in order, the banner swiped, its trailer on the card swiped to, the iPad turned both ways, pull to refresh, a title opened and the request question. Not seen on a real iPhone or iPad |
| Gratis for Mac: the iPhone and iPad app built for the Mac, with its own menus, keys, window and mouse handling | Mac 1.0 | Runs on a Mac with macOS 27.3 since 2026-12-26. See Gratis for Mac for what was checked and what was not |
| The Apple TV app offers no item management. A title's menu and bar never show Refresh metadata, Subtitles (the search that downloads a subtitle file to the server) or Delete, to any account, admins included, and Settings cannot add them back. Playing, the playback menu, marking as played, favourites, trailers and shuffle stay. The iPhone and iPad app keeps upstream's behaviour | M6 | Checked on a real Apple TV on 2026-12-08, signed in as an administrator, browsing only, with real remote presses, read from the accessibility tree with a capture of each menu. A film shows Mark as unplayed, Add to favorites, a trailers menu and a menu of Playback quality, Audio and Subtitles. A series shows Mark as played, Add to favorites, Shuffle and a menu of Trailers and Playback. A season shows the same three buttons and the playback menu. An episode shows the played and favourite buttons and the playback menu. A collection shows Mark as played, Add to favorites and Shuffle, with no menu. A long press on a card shows Go to item, Mark as played and Add to favorites. Refresh metadata, the subtitle search and Delete appear nowhere |

## Server preset

The server address is not in git. Add this line to `XcodeConfig/DevelopmentTeam.xcconfig`, which git ignores, using the address from `CLAUDE.local.md`.

```
GRATIS_SERVER_URL = https:/$()/<host>
```

Write `https:/$()/` because xcconfig reads two slashes as a comment. The value reaches the app through the `GratisServerURL` key in `Info.plist` and is read by `Shared/Gratis/GratisServerPreset.swift`, in Debug builds only. Release builds, the ones that go to TestFlight and the App Store, carry no preset: `Shared.xcconfig` empties it for Release after the include, and the code returns nil outside DEBUG. With no preset the first screen is the server screen in Gratis's look: an address, then Connect, then sign in with Quick Connect or a user name and password. An install that already has a server keeps it, and its users, through an update. A debug build also accepts `-GratisServerURL <address>` as a launch argument, which is how the unreachable server path was tested.

To sign in to a Simulator that has no remote, launch a debug build on a fresh install with `-GratisAutoQuickConnect YES`. The Quick Connect code appears by itself. Read it from a screenshot and approve it on the server.

The app does not have to be deleted to get back to that state. Quit it, remove the `lastSignedInUserID`, `users`, `servers` and `selectUserServerSelection` keys from `Library/Preferences/swiftfinApp.plist` in the app's data container, stop the Simulator's `cfprefsd` process so the edited file is read, and launch with the flag. Other settings are kept.

The Simulator build keeps its sign in token in a keychain group that starts with the development team. Setting or changing `DEVELOPMENT_TEAM` changes the group, the stored token can no longer be read, and a debug build then stops at launch with "access token missing in keychain". Sign in again as above.

To look at a screen after sign in, launch a debug build with `-GratisDebugScreen <name>`. The names are listed in `Shared/Gratis/GratisDebugScreen.swift`. `play:<item id>` plays one item and `play:<item id>@<seconds>` starts it at a position.

A debug build on tvOS also stands in for the remote. `Shared/Gratis/Debug/GratisDebugRemote.swift` listens for Darwin notifications, posted from the Mac like this.

```sh
xcrun simctl spawn booted notifyutil -p gratis.debug.<command>
```

The commands are `select`, `playPause`, `menu`, `up`, `down`, `left`, `right`, `touch`, `subtitleNext`, `subtitleOff`, `status` and `libraryChanged`, plus the home page commands listed under Home page. A press runs the handler a real press reaches in the player. It does not go through the focus engine, so it is not proof of how a real remote behaves. `subtitleNext` and `subtitleOff` call what the subtitle menu calls, without opening the menu. `status` writes what the player is doing to `Library/Caches/GratisDebug/status.json` in the app's data container. That includes the position, direct play or transcode with the server's reasons, the chosen tracks, the segments, the ranges MPV has cached and what the overlay shows. It also reports what the device says it can decode and what MPV says about its decoder, its audio output, Dolby Vision and dropped frames.

Since 2026-12-03 `status` also holds the device clock, so a position can be timed against it, and a `display` part with what tvOS says about the screen. That is whether content matching is on, whether a mode switch is in progress, the refresh rate and dynamic range the player asked for, and the refresh rate the screen is running at. The dynamic range is read as a number. On this Apple TV it was 1 for SDR, 4 for HDR10 and HDR10+ and 5 for Dolby Vision. The engine part also has the subtitle track MPV has selected, whether a first frame has been drawn, the frames dropped by the decoder and by the output, the file's frame rate and the time the last start and the last seek took.

Since the evening of 2026-12-03 `status` also has a `measure` part, from `Shared/Gratis/Debug/GratisDebugMeasure.swift`. It is there so that a check which used to ask a person for a judgment gives a number.

- `process` is the app's memory footprint, its peak, and the time tvOS started the process.
- `audioSession` is what tvOS says about the sound route: the output port, how many channels are in use and how many the route allows, the rendering mode, and whether another app is playing sound. It is the Apple TV's side of the connection, not the receiver's display.
- `nowPlaying` is the app's own entry in the system's Now Playing. Another app's entry cannot be read from inside Gratis.
- `frames` counts the display refreshes the app's main thread was late for, from a display link. `gratis.debug.framesReset` starts the count again. Frames lost inside the system's renderer are not seen by it.
- `focus` is the item the tvOS focus engine says has focus, with its frame on screen.

`gratis.debug.traceOn` samples the player ten times a second, or launch with `-GratisDebugTrace YES`. `gratis.debug.traceOff` stops and `gratis.debug.trace` writes the samples to `trace.json` next to `status.json`. Each sample has the device clock, the position, whether a first frame is drawn, the display wait, the dropped frame counts and the sound to picture drift, so a start wait can be timed to a tenth of a second.

If the app is not running, the status file on disk is the last one written. Check that its `count` changed before trusting it.

### Real remote presses

Since 2026-12-03 presses for a check are sent by a small UI test that calls `XCUIRemote`, so they pass through the tvOS focus engine as the remote's own presses do. It is a project of its own, kept outside this repo with the other device tools, and it is signed with the team's existing wildcard development profile. Nothing was added to this Xcode project for it. It also reads what has focus on the tvOS home screen and in tvOS Settings.

Found in the Simulator the same evening: once that UI test has read the accessibility tree of Gratis, opening the player in that run of the app is slow. A start that takes 1.4 seconds took 22, with the main thread stalled for seconds at a time. Presses alone do not cause it, and the home page was not slowed. So for anything timed, the test only presses, and focus is read from the app's own report and from screen captures. The debug remote is still there for scrolling the home page and for the status. It is not used for presses in a check.

To read from the server as the signed in user, launch a debug build with `-GratisDebugGET "<path>|<path>"`. Only `GET` is sent, so it cannot change the server. Each response is written next to `status.json`. This is how the segment data and the library formats were surveyed without taking a token out of the app.

On the Apple TV the same UI test runs as a small app of its own, installed for a run and removed after it. No developer or testing setting had to be turned on for it: nothing beyond the pairing of 2026-12-02. When tvOS runs short of memory it ends the services the test relies on and presses stop arriving, so the scripts check that the runner is alive before each step and start it again. See Memory on the Apple TV in the run of 2026-12-04.

After the app is killed during playback, the next `simctl launch` can land behind the tvOS home screen. Launch a second time to bring it forward. On the Apple TV the same happens after the press runner is restarted, so the scripts look at the tvOS home screen's focus first and bring Gratis forward.

New Gratis code is in `Shared/Gratis`. `GratisLogo` is the one view that shows the logo.

## Artwork

The source artwork is kept outside this repo. The tvOS icon layers, the Top Shelf images, the iPhone and iPad app icon and the in-app `gratis-lockup`, `gratis-lockup-light` and `gratis-mark` images are generated from it. To regenerate them, run this from the repo root.

```sh
xcrun --sdk macosx swift Tools/Gratis/GenerateArtwork.swift <path to the Logo folder>
```

The script scales the source files and places them on ink. It does not redraw anything.

The iPhone and iPad app icon and `gratis-lockup-light` were added to the script on 2026-12-05, and the script has not been run since. The files in the repo were made that day with `sips` for the scaling and a few lines of `python3` to place the mark on ink, with the same sizes the script uses. They carry no text or profile data from the source files. The app icon was made again on 2026-12-26 with the script's `renderPhoneIcon` alone.

## iPhone and iPad identity

Written on 2026-12-05 for the `Swiftfin` scheme, to match what the Apple TV app already had.

**Built and run in the iPhone Simulator only, and only as far as the sign in screen.** On 2026-12-05 the `Swiftfin` scheme built for the iPhone Simulator from this branch with Xcode 27.2, and the `Swiftfin tvOS` scheme built too. `swiftformat` and `swiftlint` pass. `xcodebuild -showBuildSettings` gives `com.daylinrockwood.gratis`, version 1.0 (1) and the icon `AppIcon` for both configurations.

What the Simulator showed, on an iPhone 18 Pro with iOS 27.2. Every line is from a screenshot of the Simulator. Nobody looked at a real phone.

| What | Result |
| --- | --- |
| Home screen | The icon is the mark on ink and the name under it is Gratis. The icon changed on 2026-12-26, see below. |
| Launch and splash | The lockup on ink at 0.6 and 2.6 seconds after launch. |
| First screen | With the server preset, the app opens the sign in screen, headed "Sign in to" the server's name. Quick Connect is an acid button with ink text. |

Not checked.

- Anything after sign in. Signing in a new Simulator needs a Quick Connect code approved by Daylin, so the home page, libraries, playback, settings, About, the maker line, Spotlight and `gratis` links were not run.
- iPad. No iPad Simulator was run.
- The light appearance.
- A real iPhone or iPad. No build was signed for one.
- A Release build.

- **Name.** The home screen name is Gratis. The Face ID, local network and location prompts name Gratis, and the local network prompt says Gratis server, as the English strings do.
- **Bundle identifier.** The Release configuration takes `com.daylinrockwood.gratis`, the team and the server address from `XcodeConfig/Shared.xcconfig` and the ignored file it includes, the way Debug does. Upstream had its own identifier written into Release.
- **App icon.** One icon, `AppIcon`: the mark's own tile over the whole 1024 by 1024 square, with no transparency, so iOS rounds its corners. Until 2026-12-26 it was the mark at 60 percent on ink, and the owner asked for the logo to fill the icon. Upstream's six icons and the row in settings that picked between them are gone. The picker screen itself, `AppIconSelectorView`, is still in `Shared` and nothing opens it.
- **Launch screen and splash.** The launch screen is the lockup on ink. The splash is the shared `GratisSplashView`, which is ink in every appearance.
- **Look.** Acid was already the default accent, because it is set in `Shared`. The appearance is dark until the viewer picks another. Light and System are still in Settings. In the light appearance the logo is `gratis-lockup-light`, the lockup made for light backgrounds.
- **Backgrounds.** Ink is drawn where the app draws the page itself: the launch screen and the splash. Every other page on iPhone and iPad uses the system background, which is black in the dark appearance, not ink. The home pages are ink because Gratis draws them.
- **Maker line.** About shows the logo, the maker line and the credit to Jellyfin and Swiftfin. The two settings screens end with the mark and the maker line, from `Swiftfin/Gratis/GratisMakerLineSection.swift`.
- **Links.** In About the source code row opens the Gratis repo and the licence row opens `LICENSE.md` in it. The bugs and features row is removed.
- **Spotlight.** The entry the app adds is titled Gratis.
- **Links into the app.** The app registers `gratis` and nothing else. Upstream's reader only knew its own two schemes, so `GratisDeepLink` hands it a `gratis` link in the form it reads. This is on iPhone and iPad only. By the code, on Apple TV a `gratis` link still opens the app and then does nothing.

Left alone on purpose.

- The help buttons in the admin dashboard open the Jellyfin documentation. They are for the server's administrator and the pages describe the server.
- The plugin page in the admin dashboard labels a plugin's target server version Jellyfin.
- The entitlements file asks for Access Wi-Fi Information, as upstream's does. Signing a build for a real iPhone or iPad will need an App ID for the bundle identifier with that capability. Creating one is a change in the Apple developer account, which needs Daylin's go ahead.

## Device checks

### Who runs them

Daylin decided on 2026-12-03 that there are no more in person checks. From that day Claude runs every remaining M4 and M5 check on the real Apple TV itself. Older lines in this file that say a check needs a person, a remote in hand or eyes on the TV were written before that and are kept as the record of what was known then.

- Presses go along a path that passes through the tvOS focus engine, the way the remote does. The debug remote does not, so it cannot close a check about focus. Each result says which kind of press was used.
- Every result is labelled with its source: a screen capture, the player's own report, or what tvOS reports. Nothing is described as seen or heard by a person unless a person said so.
- Where a check asked for the TV's or the receiver's own display, the result is what tvOS reports it is sending.
- Where a check asked for judgment, it is measured. Daylin decided the same day that a start wait of about 1.5 seconds for SDR and about 6 seconds for Dolby Vision is acceptable. On 2026-12-05, with the measured numbers in hand, Daylin accepted about 3 seconds for SDR. It is the switch from 60 Hz to 24 Hz, and turning frame rate matching off is not an option.
- What no tool here can know is listed apart from the results: the TV's own badge, the receiver's display, and how anything looks or sounds to a person.
- A check may change a tvOS setting only when it names it, and puts it back exactly as it was.

The pairing files, credentials and scripts for this are kept on the Mac outside every repo.

### Results

The app was first installed on a real Apple TV on 2026-12-02. It is an Apple TV 4K (2nd generation) on tvOS 27.2, signed with a development team and installed from this Mac.

| Check | Milestone | Result on the Apple TV |
| --- | --- | --- |
| Installs as Gratis with the Gratis icon on the home screen | M2 | Pass |
| The icon's layers move when focused | M2 | Pass |
| Top Shelf image shows when the app is in the top row | M2 | Not confirmed. The answer given was about the home page inside the app, which has no banner or trailer slider yet. That is M5 work. A screen capture on 2026-12-03 shows Gratis first in the top row, but another app had focus, so the Top Shelf shown was not Gratis's. Focus on the tvOS home screen cannot be moved from the Mac, so this needs the remote |
| A fresh install goes straight to sign in with no server prompt | M3 | Pass. The server screen can still be reached to pick another server, and the Gratis server is already selected |
| Sign in with Quick Connect and the library loads | M3 | Pass |
| Twenty format samples play | M4 | All 20 played for ten seconds each with the position moving. 17 direct play and 3 transcode. Read from the player's report, not watched. See Playback notes |
| Dolby Vision | M4 | The player reports the system decoder and Dolby Vision accepted on all four Dolby Vision samples. No Dolby Vision badge or picture mode switch was seen on the TV when one episode was watched, so what the TV receives is not confirmed |
| First play by hand of a Dolby Vision episode | M4 | Stayed on its first frame once. The player reported playing with the position at zero. Every later start of the same episode played, four from the Mac and one by hand. Not reproduced in 17 more cold starts on 2026-12-03. Every start does hold on the first frame for about 6 seconds while tvOS switches display mode, which is the likely explanation. See Playback notes |
| Freeze after Skip Intro and a jump back | M4 | 2026-12-03. The build without the fix froze in 2 of 3 tries. The build with the fix carried on in 3 of 3. Player's report, debug remote |
| Jumps back and forward on a direct play episode, a transcoded film and two 2160p films | M4 | 2026-12-03. Every jump resumed. Under 1 second on direct play at ordinary bitrates, up to 2.8 seconds on the 46 Mbps film and up to 4.8 seconds on the transcode. Player's report |
| Skip Intro, the 8 second timeout, the button returning on a press, credits into the next episode, two credits segments, a film's credits and the last episode of a series | M4 | 2026-12-03. All behaved as designed. Player's report and one screen capture, debug remote. Focus with a real remote is not proven |
| Subtitle track after the next episode starts | M4 | 2026-12-03. The server's English track, also after the track was changed or turned off in the episode before. Player's report |
| Twenty format samples again on the build with the fix | M4 | 2026-12-03. All 20 played. 17 direct play and 3 transcode, the same as on 2026-12-02. A screen capture of each shows a picture |
| Dropped frames on the 46 Mbps Dolby Vision film | M4 | 2026-12-03. 21 to 43 frames dropped in the first 3 seconds of each start, then none for four minutes. Player's report. Not watched |
| Play/Pause with the controls hidden pauses on the first press | M4 | 2026-12-03, on the build of `main` after pull request 6. One press paused and brought the controls up in 2 of 2 tries, and the position stayed put for 13 seconds. A second press resumed. Player's report and screen captures, debug remote |
| Skip during a pause | M4 | 2026-12-03, on the builds of pull requests 8 and 9 before each merged. A pause in the intro kept Skip Intro up with focus above the controls for 13 seconds in 3 of 3 tries, and a pause just after a Left jump did the same, and Select jumped to the end of the intro and played on. After Back it stayed in its corner with focus and Select did the same. Play/Pause resumed without skipping. A film's credits behaved the same up to the resume. Player's report and screen captures, debug remote |
| Skip button and Play/Pause with real remote presses | M4 | 2026-12-04. Pass, 17 results of 17, on the build with the Left fix of pull request 13. Real presses, the player's report and the tvOS focus engine |
| Dolby Vision, by what tvOS reports | M4 | 2026-12-04. On all four Dolby Vision titles tvOS reports the app asked for Dolby Vision, a mode switch ran and the screen runs at the title's rate. The player reports Dolby Vision accepted with hardware decode. The TV's badge is not known |
| Atmos and 7.1, by what tvOS reports | M4 | 2026-12-04. E-AC-3 Atmos is passed whole to Apple's player and tvOS reports 8 channels and an output that can carry Atmos. TrueHD 7.1 goes out as 8 channels of PCM with the fix of pull request 15. The receiver's display is not known |
| Twenty format samples from a real Select on Play | M4 | 2026-12-04. All 20 started and played. 17 direct play and 3 transcode. Steady dropped frames 0 on 19 and 2 on one. The 2160p SDR film stays at 60 Hz, a known issue. Player's report, what tvOS reports and nine captures |
| Wait at the start | M4 | 2026-12-04. Dolby Vision holds 3.4 to 6.9 seconds on the first frame. SDR holds 1.6 to 3.7 seconds, about 3 when the screen has to go from 60 Hz to 24 Hz, which is every ordinary start. That is longer than the 1.5 seconds accepted on 2026-12-03. Daylin accepted about 3 seconds on 2026-12-05. Player's trace and what tvOS reports |
| Dropped frames on the 46 Mbps Dolby Vision film | M4 | 2026-12-04. Started with the debug launch flag, 0 to 19 in the first 3 seconds of moving picture in twelve starts. Started with a real Select on Play on its page, 66 to 227 in six starts of six. The cause is not found. Daylin accepted it for now on 2026-12-05 and it is logged under Known issues. Player's report |
| Top Shelf image shows with focus on the Gratis icon | M2 | 2026-12-04. Pass. Real presses on the tvOS home screen. The home screen reports focus on the icon labelled Gratis, and a capture shows the Gratis artwork across the top |
| A title's page opens on Play | M4 | 2026-12-04. Pass on the build of pull request 14 before it merged. 33 pages in three runs, opened with a real Select. tvOS focus engine and captures |
| The home page with real remote presses | M5 | 2026-12-04. Every check run passed: launch, start focus, the banner and its trailers, the rows, headings, a film straight after a trailer and focus after Back. Check 12 was not run and one step of check 10 used a different film. Real presses, the tvOS focus engine, the app's report, the player's trace. See Home page |
| The home page, the whole run again and check 12 | M5 | 2026-12-05. Pass on the build that was merged, which draws its top three rows first. 45 results, none failed but one step of check 10 that could not be run because its film is not in Continue Watching. Check 12 passed twice and both tvOS switches were put back as found. Real presses, the tvOS focus engine, the app's report, the player's trace, the tvOS Settings accessibility tree. See Checked on the real Apple TV on 2026-12-05 |
| A banner trailer leaves another app's sound playing | M5 | 2026-12-04. Failed on the first build, tvOS interrupted a test tone when the first trailer started. Pass after the fix, 86.5 seconds of tone in 86.5 seconds of clock through two trailers. The tone app's own log and tvOS's sound session. Not listened to |

To build for the device, take its id from `xcodebuild -showdestinations` and use `-destination "platform=tvOS,id=<id>"` with `-allowProvisioningUpdates`. Selecting it by name fails because it is listed twice. Install the app from `Debug-appletvos` with `xcrun devicectl device install app`. The debug remote works on the device too. Post a command with `xcrun devicectl device notification post --name gratis.debug.<command>` and fetch `status.json` with `xcrun devicectl device copy from`.

To see what the Apple TV is drawing without being in the room, capture its screen from the Mac.

```sh
xcrun devicectl device capture screenshot --device <id> --destination <file>.png
```

The capture is what the Apple TV draws, at 3840 by 2160. It is not a photo of the TV, so it says nothing about the picture mode the TV chose, its brightness or its colour. On 2160p Dolby Vision titles the capture sometimes fails with "connection was invalidated", because tvOS stops its own capture helper for using too much memory. Gratis keeps playing when that happens. On 2026-12-04 this was traced to the Apple TV running out of memory, and a capture of a 2160p HDR picture is what tips it over. tvOS then also ends the service the press runner needs. So take no capture during 2160p HDR playback in a run that still has presses to send.

A launch from the Mac with the play flag twice left the tvOS home screen showing instead of Gratis on 2026-12-03. No crash report was written and it did not happen when tried on purpose. Read the status or take a capture to be sure a launch worked.

## Upstream branding still to remove

- The icon picker screen, `Shared/Views/AppIconSelectorView.swift` with `Shared/Objects/AppIcons.swift`, is still in the code. No row opens it and its images are removed.
- The two screenshot test targets still carry upstream's bundle identifier. They are not part of the app.
- Strings in languages other than English named Swiftfin and Jellyfin. On 2026-12-05 the name was replaced by Gratis in the 17 strings the app still uses, in 44 languages, by a plain swap of the name. Nobody who reads those languages checked the grammar around it. Strings no code reads any more were left as they are.
- `Documentation`, the top level `Resources` folder, `fastlane`, the issue templates and the workflow files are upstream's, not part of the app. They are left so that upstream merges stay clean. `README.md` is Gratis's own since 2026-12-05.
- The built product is still `Swiftfin.app`, because the target keeps upstream's name. The name the app gives the server was changed to `Gratis tvOS` on 2026-12-05.

## Playback notes

### Read this first

Most of this section was measured on 2026-12-02 in the Apple TV 4K (4th generation) simulator on a Mac. **Simulator results are not Apple TV results.** The Simulator has no hardware video decoder, no Dolby Vision, no HDR display and no audio passthrough, and it reports different abilities to the server than a real Apple TV does. The server decides direct play or transcode from what the device reports. The same samples were then run on a real Apple TV, and those results have their own table below. Where the two differ, the Apple TV table is the one to trust. A second Apple TV run on 2026-12-03 checked the freeze fix, jumps, Skip, the start of a Dolby Vision episode and dropped frames. It has its own section. A third run on 2026-12-04 used real remote presses. M4 was closed on 2026-12-05. See M4 checks and Known issues.

**No Apple TV result in this file comes from a person watching the TV.** Each one is the player's own report, what tvOS reports, or a capture of the screen the Apple TV draws, read on the Mac. The few things a person did see are named as such.

The player was the default, MPV. The native player was not sampled.

### What the library holds

Surveyed with read only requests. 368 films and 3885 episodes in 54 series. Every file is MKV.

| Kind | Formats found |
| --- | --- |
| Video | HEVC Main 10 SDR is most of the library. Also HEVC 8 bit, H.264, HEVC HDR10, HDR10+, Dolby Vision with an HDR10 or HDR10+ base, one film that is Dolby Vision only, and three AV1 films |
| Audio | AAC, E-AC-3 with and without Atmos, AC-3, DTS, DTS-HD MA, TrueHD with Atmos, Opus and FLAC |
| Subtitles | SubRip in almost every file. Also PGS, DVD subtitles and a few ASS tracks |

### Direct play against transcode in the Simulator

Ten episodes and ten films, one for each format combination. Episodes started at 0:20 and films at 1:00. Each was left to run and its position was read twice to see that it moved.

| Sample | Result in the Simulator |
| --- | --- |
| Episode, HEVC Main 10 SDR 1080p, AAC 5.1 | Direct play |
| Episode, HEVC Main 10 SDR 1080p, E-AC-3 5.1 | Direct play |
| Episode, HEVC Main 10 SDR 1080p, AC-3 5.1 | Direct play |
| Episode, HEVC 8 bit 1080p, AAC stereo | Direct play |
| Episode, HEVC Main 10 1080p, FLAC 5.1 | Direct play |
| Episode, H.264 1080p, E-AC-3 5.1 | Direct play |
| Episode, HEVC 2160p HDR10, DTS-HD MA 5.1 | Direct play |
| Episode, HEVC 2160p HDR10+, E-AC-3 Atmos | Direct play |
| Film, HEVC 2160p SDR, AAC 5.1 | Direct play |
| Film, HEVC 2160p HDR10, TrueHD Atmos 7.1 | Direct play |
| Film, H.264 1080p, AAC stereo | Direct play |
| Film, H.264 1080p, DTS 5.1 | Direct play |
| Film, H.264 1080p at 36 Mbps, DTS-HD MA 5.1 | Direct play |
| Episode, HEVC SD anamorphic, AC-3 mono | Transcode. Server reason `AnamorphicVideoNotSupported`. Plays |
| Film, AV1 1080p SDR, Opus stereo | Transcode. Server reason `VideoCodecNotSupported`. Plays after a start of up to 15 seconds |
| Film, AV1 2160p HDR10, Opus 7.1, PGS subtitles | Transcode. Server reason `VideoCodecNotSupported`. The server burns the PGS subtitles into the picture. Plays, and the first try took more than 17 seconds to start |
| Film, Dolby Vision only 2160p, E-AC-3 7.1 | Transcode. Server reason `VideoRangeTypeNotSupported`. Plays at about half speed in the Simulator |
| Episode, Dolby Vision with HDR10 base 2160p, E-AC-3 Atmos | Does not play in the Simulator. See below |
| Film, Dolby Vision with HDR10+ base 2160p, E-AC-3 Atmos | Does not play in the Simulator. See below |
| Film, Dolby Vision with HDR10+ base 2160p at 46 Mbps, TrueHD | Does not play in the Simulator. See below |

13 of 20 play directly. 4 transcode and play. 3 fail.

The three failures are all Dolby Vision with an HDR10 or HDR10+ base. The Simulator does not report Dolby Vision decoding, so the server answers `VideoRangeTypeNotSupported` and sends the same HEVC video over HLS with the Dolby Vision data still in it. The Simulator has no hardware HEVC decoder, MPV falls back to software, and its video output refuses software Dolby Vision. The player shows "Unable to load this item". A real Apple TV 4K reports Dolby Vision decoding and decodes in hardware, so this is expected to be a Simulator limit. It is the first thing to check on the device, because if it does happen there it affects every Dolby Vision title in the library.

Direct play in the Simulator also says nothing about sound. Atmos, TrueHD and DTS-HD are decoded by MPV to PCM. What reaches a receiver from the real Apple TV has to be listened to.

### Direct play against transcode on the Apple TV

Run on 2026-12-02 on an Apple TV 4K (2nd generation) with tvOS 27.2, with the same twenty samples and the MPV player. Each was started from the Mac with the debug launch flag, left for about ten seconds and read twice with the debug `status` command. The position moved in real time on all twenty.

**Nobody watched or listened to this run.** The table records what the server decided and what the player reported about itself. It does not prove the picture looked right, that the TV switched mode or what the receiver was sent.

The device told the server it has an HDR display, Dolby Vision and HEVC, and no AV1.

| Sample | Result on the Apple TV | Sound as the player reports it |
| --- | --- | --- |
| Episode, HEVC Main 10 SDR 1080p, AAC 5.1 | Direct play | Decoded to 5.1 PCM |
| Episode, HEVC Main 10 SDR 1080p, E-AC-3 5.1 | Direct play | E-AC-3 passed through |
| Episode, HEVC Main 10 SDR 1080p, AC-3 5.1 | Direct play | AC-3 passed through |
| Episode, HEVC 8 bit 1080p, AAC stereo | Direct play | Decoded to stereo PCM |
| Episode, HEVC Main 10 1080p, FLAC 5.1 | Direct play | Decoded to 5.1 PCM |
| Episode, H.264 1080p, E-AC-3 5.1 | Direct play | E-AC-3 passed through |
| Episode, HEVC 2160p HDR10, DTS-HD MA 5.1 | Direct play | Decoded to 5.1 PCM |
| Episode, HEVC 2160p HDR10+, E-AC-3 Atmos | Direct play | E-AC-3 passed through |
| Episode, Dolby Vision with HDR10 base 2160p, E-AC-3 Atmos | Direct play. Dolby Vision profile 8.1 accepted | E-AC-3 passed through |
| Film, HEVC 2160p SDR, AAC 5.1 | Direct play | Decoded to 5.1 PCM |
| Film, HEVC 2160p HDR10, TrueHD Atmos 7.1 | Direct play | Decoded to 7.1 PCM, so the Atmos height objects are not sent |
| Film, H.264 1080p, AAC stereo | Direct play | Decoded to stereo PCM |
| Film, H.264 1080p, DTS 5.1 | Direct play | Decoded to 5.1 PCM |
| Film, H.264 1080p at 36 Mbps, DTS-HD MA 5.1 | Direct play | Decoded to 5.1 PCM |
| Film, Dolby Vision with HDR10+ base 2160p, E-AC-3 Atmos | Direct play. Dolby Vision profile 8.1 accepted | E-AC-3 passed through |
| Film, Dolby Vision only 2160p, E-AC-3 7.1 | Direct play. Dolby Vision profile 5 accepted | E-AC-3 passed through |
| Film, Dolby Vision with HDR10+ base 2160p at 46 Mbps, TrueHD | Direct play. Dolby Vision profile 8.1 accepted. The player counted 57 dropped frames in the first ten seconds and a frame rate of 59.94, the only sample that dropped any | Decoded to 7.1 PCM |
| Episode, HEVC SD anamorphic, AC-3 mono | Transcode. Server reason `AnamorphicVideoNotSupported`. Plays | AC-3 passed through |
| Film, AV1 1080p SDR, Opus stereo | Transcode to H.264. Server reason `VideoCodecNotSupported`. Plays | Decoded to stereo PCM |
| Film, AV1 2160p HDR10, Opus 7.1, PGS subtitles | Transcode to H.264. Server reason `VideoCodecNotSupported`. The server burns the PGS subtitles into the picture. Plays | Decoded to 7.1 PCM |

17 of 20 play directly. 3 transcode and play. None fail.

What changed from the Simulator.

- All four Dolby Vision samples play directly through VideoToolbox, the system decoder, with Dolby Vision accepted. The player confirmed hardware decoding on one of them and gave no answer on the other three. The three that failed in the Simulator and the one that transcoded there were Simulator limits.
- The AV1 transcode comes out as SDR H.264, so the 2160p HDR10 AV1 film loses its HDR. This Apple TV has no AV1 decoder. Only three films are AV1.
- The server's default English subtitle was selected on every sample.

Still open on the device.

- When one Dolby Vision episode was watched by hand, no Dolby Vision badge showed and the TV did not change picture mode. The player's report says the display can show HDR. On 2026-12-03 tvOS reported that content matching is on, that the player asked for Dolby Vision at 23.98 Hz, and that a mode switch ran and the screen then ran at 24 frames a second. So the Apple TV says it switched. Whether the TV showed Dolby Vision still has to be seen on the TV.
- Passed through means the player handed the original E-AC-3 or AC-3 to the system. Whether a receiver shows Atmos for the E-AC-3 Atmos samples has to be read off the receiver.
- TrueHD and DTS-HD are decoded in the app. That is expected on Apple TV, which has no way to pass them through.

### Apple TV run on 2026-12-03

Run from the Mac on the same Apple TV with nobody in the room. **Nobody watched the TV, listened to it or held the remote.** Every result is the player's report, tvOS's report or a screen capture. Every press was sent by the debug remote, which does not go through the focus engine, so none of this proves how a real remote behaves.

The freeze after Skip and a jump back was tried first on the build from 2026-12-02, which did not have the fix, and then on a build with it. That is written up under the freeze below.

**Jumps back and forward with the fix.** Left and Right were pressed several times in a row with the controls hidden. The time is from the press until the position ran in step with the device clock again.

| Title | Jump back | Jump forward |
| --- | --- | --- |
| Episode, H.264 1080p, direct play | 0.7 to 1.0 seconds | 0.7 to 0.8 seconds |
| Film, HEVC 2160p HDR10 at 12 Mbps, direct play | 0.6 to 0.9 seconds | 0.6 to 0.7 seconds |
| Film, Dolby Vision 2160p at 46 Mbps, direct play | 1.6 to 2.8 seconds | 2.1 seconds |
| Film, AV1 1080p, transcode | 3.5 to 4.8 seconds when the jump lands before the point the transcode started from. 0.9 seconds otherwise | 0.9 seconds |

Every jump resumed. Reading from the server again costs under a second at ordinary bitrates. The slow ones are the 46 Mbps film and a jump back on a transcode, where the server has to start a new transcode.

**Skip.** On an episode with an intro, a recap, credits and a next episode.

- Skip Intro came up when the controls left, with the button focused as the app reports it. Left alone it went after 7.6 and 8.4 seconds in two tries.
- After it had gone, each of Up, Down, Select, a touch, Left, Right and Play/Pause brought it back. Select, Up, Down and the touch changed nothing else. Left and Right also jumped 15 seconds. Play/Pause also brought the controls up.
- Select with the button up skipped to the end of the intro.
- The credits skipped by themselves and the next episode started with the server's English subtitle track.
- On the episode with two credits segments, the first skipped, the scene between them played, the second skipped and the next episode started, with Skip Recap on offer.
- On a film, the credits played and Skip Credits was offered for about 8 seconds and came back on Up. Select on it went to the end and the player closed.
- On the last episode of a series, the credits played and Skip Credits was offered. Nothing followed.
- With the track changed to another one, and again with subtitles turned off, the next episode still started with the server's English track. MPV reported the same track.
- Back with the Skip button up and the controls hidden closed the player. With the controls up, the first Back hid them and the second closed the player. A capture after it shows the Gratis home page.

**The start of a Dolby Vision episode.** The episode that stayed on its first frame once was cold started 17 times. It played every time, with no errors or warnings in the console.

Every start has a hold. The first frame is drawn, the position stays at 0.2 seconds for about 6 seconds, and then playback runs. During the hold tvOS reports a display mode switch. The player first asks for HDR10 at 23.98 Hz and then for Dolby Vision. MPVUI, the package that wraps MPV, pauses MPV for as long as tvOS says a switch is in progress and reports playing while it does. It has no time limit on that wait. SDR titles hold for about 1.5 seconds and HDR10 titles for about 5.

This is the likely explanation for the first frame that stayed on 2026-12-02. It looked the same in the player's report, playing with the position not moving. It is not proven, because the hold always ended here. If tvOS ever failed to report the end of a switch, playback would stay held. That was not seen.

One thing was wrong and is fixed. Upstream's native player sets `isWaitingForDisplay` during this hold and the MPV player never did, so the app thought it was playing. `GratisDisplaySwitch` now reads the same tvOS state and the MPV player sets it. In 12 cold starts before the change it was never true. In 5 after, it was true through the hold and false once playback ran. The controls stayed up through the hold. By the code, the app also tells the system's Now Playing that the position is not advancing while the flag is true. That part was read in the code and not measured. The hold is no shorter. Shortening it would mean turning display matching off or changing MPVUI, and neither was done.

**Dropped frames on the 46 Mbps Dolby Vision film.** The film is 59.94 frames a second and the screen ran at 60. In four starts the player counted 43, 32, 30 and 21 dropped frames, all in the first 3 seconds, around the mode switch. One start was then left for four minutes. The count did not rise, the decoder dropped none, and the position kept step with the clock. tvOS wrote one CPU usage report for Gratis while this film played, 63 percent averaged over 142 seconds, with no action taken.

**The twenty samples again.** All twenty played on the build with the fix. 17 direct play and 3 transcode. Against the run from 2026-12-02, 18 gave the same answer on every field compared. Those were the state, direct play or transcode with the server's reason, the decoder, the audio path, Dolby Vision, dropped frames and the subtitle track. One film's decoder answer went from unknown to hardware. The 46 Mbps film dropped 32 frames at its start where it had dropped 57.

A screen capture was taken of each sample while it played. On 18 of them two captures a few seconds apart were taken and they differed. On the Dolby Vision episode and the 46 Mbps Dolby Vision film the capture failed during that pass, so each has one capture from earlier in the run. The captures show a picture with normal colour on all twenty, the English subtitle drawn where a line was being spoken, and the Skip button in ink on acid at the bottom right. A capture cannot show what the TV did with the signal.

**Other things seen.**

- With the controls hidden, the first Play/Pause press only brought the controls up and a second press paused. That was upstream's behaviour. Gratis changed it later the same day. See How Play/Pause behaves.
- The test plays left resume points and watched marks on the test account, as any playback does.

### Apple TV run on 2026-12-04

The first run with real remote presses on the Apple TV. Run from the Mac. **Nobody watched the TV, listened to it or held the remote.** Unless a line says otherwise, every press was a real remote press sent by the `XCUIRemote` runner, which goes through the tvOS focus engine. Each result names its source: the player's own report, what tvOS reports, the tvOS focus engine, or a screen capture. A capture here was read by Claude from the Mac. It is what the Apple TV drew, not what the TV showed.

The checks are the eight under M4 checks. They ran on `main`, and again on the fixes of pull requests 13, 14 and 15 before each merged.

**Checks 1 and 7, the Skip button and Play/Pause.** Pass, 17 results of 17, on the build with the Left fix of pull request 13. Source: real presses, the player's report and the tvOS focus engine. Skip Intro took focus when it came up, left about 8 seconds later, and came back with focus on a Select. Select on it landed 2 seconds past the end of the intro and the picture played on. Left and Right each jumped once with the button up, 13 to 17 seconds as the player reports the position against the running clock. One Play/Pause press paused and brought the controls up and a second resumed. A pause in the intro kept the button up with focus above the controls for 10 seconds, Down moved focus to the controls and Up moved it back, and Select skipped and played on. One Back press with the controls hidden closed the player. The run before the fix is how the lost Left press was found. See How Skip behaves.

**Check 2, Dolby Vision.** What tvOS reports: on the Dolby Vision episode and on two Dolby Vision films the app asked for Dolby Vision at 23.98 Hz, a display mode switch ran for 4.4 to 6.0 seconds, and the screen then ran at 24 frames a second. On the 46 Mbps Dolby Vision film the app asked for Dolby Vision at 59.94 Hz and the screen ran at 60. The player reports profile 8 on three of them and profile 5 on the fourth, each accepted, with the system's hardware decoder. One capture of a Dolby Vision film was read, taken before the restart described below: a whole letterboxed picture with ordinary colour and a subtitle on it. By the rule of 2026-12-03 what tvOS reports is the result, so this passes. Whether the TV showed its badge is not known.

**Check 3, Atmos and 7.1.** The E-AC-3 Atmos titles are handed whole to Apple's own player. The player reports the output format as E-AC-3 passed through. tvOS reports 8 output channels in use and that the output can carry Dolby Atmos. tvOS does not say in so many words that Atmos is being sent: its rendering mode for the app's audio session read not applicable on every title. The TrueHD 7.1 film is decoded in the app to 7.1 PCM, and with the fix of pull request 15 tvOS sends 8 channels for it. Before the fix it sent 2 or 8 depending on the title before. See How many channels tvOS sends. What the receiver displays is not known.

**Check 4, one title of every format.** All twenty started from a real Select on Play and played. 17 direct play and 3 transcode, as before. For each one the player was read twice, 9 to 47 seconds apart, with no capture in between. The table is the clean run: the ten episodes and two films from 09:54 to 10:17 and the last eight films from 11:06 to 11:23, after the Apple TV was restarted. Times are seconds after the Select press.

| Sample | First frame, then moving | Mode switch flagged by tvOS, seconds | Frames dropped: before moving, in the first 3 seconds, then steady | What the app asked tvOS for, and the screen's rate after |
| --- | --- | --- | --- | --- |
| Episode, HEVC Main 10 SDR 1080p, AAC 5.1 | 2.6, then 5.4 | 3.1 | 1, 0, 0 in 14 s | SDR at 23.98 Hz. Screen at 24 |
| Episode, HEVC Main 10 SDR 1080p, E-AC-3 5.1 | 2.3, then 5.7 | 3.1 | 0, 0, 0 in 12 s | SDR at 23.98 Hz. Screen at 24 |
| Episode, H.264 1080p, E-AC-3 5.1 | 2.4, then 5.6 | 3.0 | 0, 0, 0 in 9 s | SDR at 23.98 Hz. Screen at 24 |
| Episode, HEVC Main 10 SDR 1080p, AC-3 5.1 | 2.5, then 5.8 | 2.9 | 0, 0, 0 in 12 s | SDR at 23.98 Hz. Screen at 24 |
| Episode, HEVC 8 bit 1080p, AAC stereo | 2.0, then 4.8 | 2.7 | 0, 0, 0 in 16 s | SDR at 23.98 Hz. Screen at 24 |
| Episode, Dolby Vision with HDR10 base 2160p, E-AC-3 Atmos | 3.2, then 9.7 | 6.0 | 0, 0, 2 in 46 s | Dolby Vision at 23.98 Hz. Screen at 24 |
| Episode, HEVC 2160p HDR10+, E-AC-3 Atmos | 2.4, then 6.1 | 3.0 | 0, 0, 0 in 19 s | HDR10 at 23.98 Hz. Screen at 24 |
| Episode, HEVC 2160p HDR10, DTS-HD MA 5.1 | 2.9, then 5.6 | 2.8 | 11, 1, 0 in 45 s | HDR10 at 23.98 Hz. Screen at 24 |
| Episode, HEVC SD anamorphic, AC-3 mono. Transcode | 4.5, then 8.1 | 3.0 | 0, 0, 0 in 16 s | SDR at 23.98 Hz. Screen at 24 |
| Episode, HEVC Main 10 1080p, FLAC 5.1 | 2.0, then 4.8 | 3.0 | 4, 0, 0 in 15 s | SDR at 23.98 Hz. Screen at 24 |
| Film, HEVC 2160p SDR, AAC 5.1 | 2.5, then 2.4 | 0.0 | 0, 0, 0 in 47 s | SDR at 23.98 Hz. Screen at 60 |
| Film, H.264 1080p, AAC stereo | 2.0, then 5.2 | 3.1 | 1, 0, 0 in 9 s | SDR at 23.98 Hz. Screen at 24 |
| Film, HEVC 2160p HDR10, TrueHD Atmos 7.1 | 4.3, then 8.8. Resumed at 11:37 | 4.8 | 0, 0, 0 in 14 s | HDR10 at 23.98 Hz. Screen at 24 |
| Film, Dolby Vision with HDR10+ base 2160p, E-AC-3 Atmos | 8.0, then 11.4. Resumed at 12:30 | 4.4 | 0, 0, 0 in 14 s | Dolby Vision at 23.98 Hz. Screen at 24 |
| Film, Dolby Vision only 2160p, E-AC-3 7.1 | 2.6, then 9.5 | 6.0 | 0, 0, 0 in 14 s | Dolby Vision at 23.98 Hz. Screen at 24 |
| Film, AV1 2160p HDR10, Opus 7.1. Transcode | 10.6, then 13.5 | 2.9 | 0, 0, 0 in 14 s | SDR at 23.98 Hz. Screen at 24 |
| Film, AV1 1080p SDR, Opus stereo. Transcode | 9.2, then 12.1 | 3.0 | 0, 0, 0 in 14 s | SDR at 23.98 Hz. Screen at 24 |
| Film, H.264 1080p, DTS 5.1 | 5.6, then 7.2 | 2.9 | 0, 0, 0 in 14 s | SDR at 23.98 Hz. Screen at 24 |
| Film, H.264 1080p at 36 Mbps, DTS-HD MA 5.1 | 5.3, then 7.1 | 3.0 | 0, 0, 0 in 14 s | SDR at 23.98 Hz. Screen at 24 |
| Film, Dolby Vision with HDR10+ base 2160p at 46 Mbps, TrueHD | 5.8, then 12.3. Resumed at 0:27 | 5.8 | 7, 227, 0 in 15 s | Dolby Vision at 59.94 Hz. Screen at 60 |

- Steady dropped frames were 0 on 19 of 20 and 2 in 46 seconds on the Dolby Vision episode. Source: the player's report.
- Sound to picture drift at the steady read was under 0.0005 seconds on all twenty. The worst value in the trace, from 2 seconds after the picture moved, was under 0.002 seconds on fifteen and under 0.03 on two. On the three Dolby Vision titles with the longest switch it reached 0.11, 0.20 and 0.64 seconds and came back by itself. Source: the player's report.
- The server's English subtitle track was selected on all twenty. Source: the player's report.
- Captures of nine titles were read, with SDR, HDR10, HDR10+ and Dolby Vision among them and the SD anamorphic episode pillarboxed. Each shows a whole picture with ordinary colour, and a subtitle where a line was being spoken. A capture is an SDR image, so it says little about HDR colour.
- The sound channel fault was found in this run. It is fixed. See How many channels tvOS sends.
- The 2160p SDR film stayed at 60 Hz. See Found and left open below.

**Check 5, the wait at the start.** Measured from the player's ten times a second trace, against the device clock.

| Kind of title | Starts | tvOS mode switch, seconds | Hold on the first frame, seconds | Select to a moving picture, seconds |
| --- | --- | --- | --- | --- |
| SDR at 23.976, direct play | 9 | 2.7 to 3.1 | 1.6 to 3.5 | 4.8 to 7.2 |
| SDR at 23.976, transcode | 3 | 2.9 to 3.0 | 3.0 to 3.7 | 8.1 to 13.5 |
| The 2160p SDR film, which got no switch | 1 | 0 | 0 | 2.4 |
| HDR10 and HDR10+ | 3 | 2.8 to 4.8 | 2.6 to 4.6 | 5.6 to 8.8 |
| Dolby Vision | 4 | 4.4 to 6.0 | 3.4 to 6.9 | 9.5 to 12.3 |

- The Dolby Vision wait is the "about 6 seconds" Daylin accepted on 2026-12-03.
- The SDR wait is not the "about 1.5 seconds" accepted that day. Every SDR title at 23.976 frames a second makes tvOS switch the screen from 60 Hz to 24 Hz, and tvOS flags that switch for about 3 seconds. The picture cannot move until it ends. One SDR episode started three times in a row found the screen back at 60 Hz each time and held 3.5 to 3.9 seconds on its first frame, with 3.0 seconds flagged each time.
- Where the 1.5 came from, as far as the numbers show: the hold is short only when the first frame arrives late or the screen is already at 24 Hz. Two films whose first frame came 5.3 and 5.6 seconds after Select held 1.6 and 1.8 seconds. Three resumed starts of one episode made shortly after it had last played were flagged for 0 to 1.4 seconds and held 0.8 to 1.6 seconds.
- **Open, for Daylin.** Whether about 3 seconds on the first frame for SDR is acceptable. It is the cost of matching the frame rate, which is a tvOS setting and not something a check may change. Until Daylin answers, check 5 is not marked as passed and M4 stays open.
- **Answered on 2026-12-05.** Daylin accepts an SDR start wait of about 3 seconds. Check 5 passes.

**Check 6, the 46 Mbps Dolby Vision film.** This film is 59.94 frames a second and the screen runs at 60. Source: the player's report.

| How it was started | Starts | Frames dropped before the picture moved | In the first 3 seconds after | After that |
| --- | --- | --- | --- | --- |
| From 0:00, debug launch flag, press runner stopped | 3 | 8, 16, 14 | 0, 0, 0 | 0 in 10 seconds |
| From 0:00, debug launch flag, press runner serving | 3 | 15, 9, 9 | 0, 0, 1 | 0 or 1 in 10 seconds |
| From 2:00, debug launch flag | 3 | 8, 10, 12 | 15, 0, 19 | 0 in the next 7 seconds |
| From 0:00, debug launch flag, the app asked for its status back to back for 30 seconds | 3 | 11, 11, 10 | 10, 13, 11 | 0 in the next 7 seconds |
| Real Select on Play on the film's page, starting at 0:27, 0:04 and 0:03, status asked for back to back | 3 | 7, 3, 2 | 227, 131, 66 | 0 in 15 seconds on the one that was read on |
| Real Select on Play on the film's page, resumed at 10:34 to 11:25, nothing asked of the app for 30 seconds | 3 | 21, 27, 19 | 106, 101, 108 | 0, 221 and 47 more in the next 7 seconds |

Started with the debug launch flag, the film drops next to nothing once the picture moves, from 0:00 or from 2:00. Frames dropped before it moves are behind the held first frame. Started the way a viewer starts it, with Select on Play on its page, it dropped 66 to 227 frames in its first 3 seconds in six starts of six, which at 59.94 frames a second is 1 to 4 seconds of picture. After the first ten seconds it plays clean either way.

Two explanations were tried and ruled out the same day.

- The test's own reads. Asking the app for its status back to back through a debug flag start cost about ten frames, not a hundred. And the Select starts dropped as many with no reads at all.
- The playback controls, which are up at the start of a film opened by hand and hidden after a debug flag start. With the film playing steadily, a real Select brought the controls up for ten seconds, twice. Nothing was dropped while they were up.

What is left is the difference between the two ways in: the film's own page under the player, and whatever the player does on a start from Play that it does not do on a debug flag start. That was not looked into further. The other Dolby Vision titles, at 23.976 frames a second, dropped nothing in their first 3 seconds from a real Select.

**Check 8, the Top Shelf.** Pass. With real presses on the tvOS home screen, focus was put on the icon in the top row. The tvOS home screen's own accessibility report gives the focused icon's label as "Gratis". A capture taken 3.5 seconds later shows the Gratis logo and wordmark on ink across the top of the screen.

**A title's page opens on Play.** Daylin's decision of 2026-12-04. Pass on the Apple TV before pull request 14 merged: 33 pages opened by a real Select in three runs. See the Gratis features table.

**Memory on the Apple TV.** During 2160p playback this Apple TV, a 2nd generation 4K, has almost no free memory. tvOS's own memory reports from the morning show 9 to 20 MB free, with tvOS's display server at 1.5 to 1.65 GB, Gratis at 475 to 640 MB, the system's media playback service at 470 to 590 MB and its video decoder at 290 to 420 MB. tvOS then ends its developer helpers: the screen capture service, the service the press runner needs and others. Gratis itself was never ended. A screen capture of a 2160p HDR picture is what tips it over. With no captures the press runner stayed up through three minutes of 2160p Dolby Vision.

- After two hours of this the Apple TV was slow to start anything. A Dolby Vision film showed its first frame 16 seconds after Select. The Apple TV was restarted from the Mac at 11:04 with `xcrun devicectl device reboot` and was back in about 75 seconds. No setting was changed by that. The films run before the restart are left out of the table above.
- After the restart no capture was taken during 2160p HDR playback, so three of the four Dolby Vision titles have no capture from today. A capture of each of the twenty was read on 2026-12-03.
- The display server was already at 0.87 to 1.05 GB with the Apple TV idle before the restart. Whether a person using the Apple TV all evening would meet the same slow starts is not known.

**Settings on the Apple TV.** No developer or testing setting had to be turned on for the press runner. No tvOS setting was changed in the M4 run.

**Found and left open.** On 2026-12-05 Daylin accepted the first two for now and the third outright. The first two are logged under Known issues.

- The 2160p SDR film stays at 60 Hz. The app asked tvOS for SDR at 23.98 Hz, tvOS flagged no mode switch, and the screen stayed at 60 frames a second, in 2 starts of 2. Every other 23.976 title went to 24. The picture moved 2.4 seconds after Select, the quickest start of the twenty, and the player dropped no frames, but a 23.976 film on a 60 Hz screen has uneven frame pacing that the player's count does not see. The cause is not known. The request is built inside the MPVUI package.
- The 46 Mbps Dolby Vision film drops 66 to 227 frames in its first 3 seconds when started with Select on Play from its page. Cause not found. See check 6 above.
- The SDR wait above.

**What no tool here can know.** Whether the TV was on, which picture mode it chose and whether it showed a Dolby Vision badge. What the receiver displayed. How any of it looks or sounds to a person.

### Known issues

Two faults found on the Apple TV on 2026-12-04. Daylin accepted both for now on 2026-12-05 so that M4 could close. Neither is fixed. They are logged here to be looked at later. The measurements are in the Apple TV run on 2026-12-04, under check 6 and under Found and left open.

**The 46 Mbps film drops frames in its first seconds when it is started from its page.** The film is 2160p Dolby Vision with an HDR10+ base at 59.94 frames a second, with TrueHD sound. Source for every number: the player's report. Nobody watched it.

| How it was started | Starts | Frames dropped in the first 3 seconds of moving picture |
| --- | --- | --- |
| A real Select on Play on the film's page, the way a viewer starts it | 6 | 66 to 227, in six of six |
| The debug launch flag `-GratisDebugScreen play:<id>@<seconds>`, no press | 12 | 0 to 19 |

- 66 to 227 frames at 59.94 frames a second is 1 to 4 seconds of picture. After about ten seconds it plays clean either way.
- The difference is the way in, not the film's position. Flag starts from 0:00 and from 2:00 were both clean. Select starts from near 0:00 and from past ten minutes both dropped.
- Ruled out: the test's own reads of the app's status, which cost about ten frames, and the playback controls being on screen, which cost none in steady play.
- Not looked into: what a start from Play does that a flag start does not. The film's own page is still under the player, and the player is opened along another path.
- The three other Dolby Vision titles, at 23.976 frames a second, dropped nothing in their first 3 seconds from a real Select. So it may need the high frame rate, the high bitrate or both.
- The scripts that start the film both ways and count are in the private device tools.

**The 2160p SDR film stays at 60 Hz.** The film is HEVC 2160p SDR at 23.976 frames a second with AAC 5.1. Source: what tvOS reports and the player's report.

- The app asked tvOS for SDR at 23.98 Hz, tvOS flagged no mode switch, and the screen stayed at 60 frames a second, in 2 starts of 2.
- Every other title at 23.976 frames a second, SDR or HDR, was switched to 24.
- The player dropped no frames. A 23.976 film on a 60 Hz screen has uneven frame pacing that the player's count does not see.
- The cause was found on the Apple TV on 2026-12-07 with `GratisDebugDisplayTry`, on a Release build with the debug report compiled in, on a test account, with a real Select on Play. Source: what tvOS reports to the app.
  - With the film playing, the player's request for 23.976 Hz SDR was in place and the screen stayed at 60, in 2 starts of 2.
  - Asking again for 23.976 Hz while that request was in place did nothing, at 2160p, at 1080p, with 8 bits, with no colour description and as H.264.
  - Asking for 24.000 Hz switched the screen to 24 in about 2 seconds.
  - The player's own request, cleared and made again 2 seconds later, switched the screen to 24.
  - With no film playing, the 2160p 23.976 request switched the screen to 24.
  - So tvOS accepts the request, and asking for the same thing again changes nothing.
- The cause was measured on the Apple TV on 2026-12-08, with the requested rate, the screen's rate and the player's frame rate added to the app's 10 Hz trace. Source: what tvOS reports to the app and the player's report.
  - The MPV player library builds its display request from the frame rate it measures over its last frames, not from the file's own rate, and makes a new request each time that number changes.
  - On this film the number starts at 18.9 to 23.9 and creeps to 23.976 over about 4.5 seconds. The player made 42 to 46 requests in that time, one every tenth of a second, and 39 to 43 of them were for a rate no display mode has. tvOS acted on none of them, the last and correct one included.
  - On the other titles tried the number is 23.976 from the first frame. The player makes one request and tvOS switches at once.
  - A request for a rate no mode has, followed at once by the request that was in place, switched the screen from 60 to 24 with one mode switch of 3.0 seconds.
  - Clearing the request is a mode switch of its own. The picture held for 2.5 seconds on the clear, and a request put back during that hold was lost. The first fix worked that way and failed on the Apple TV: two holds, and the screen ended at 60.
  - The same pair of requests on a screen already at 24 holds the picture for 2.5 seconds for nothing. So it must only be made when it is needed.
- The fix is `GratisDisplayRequestAgain`. It reads the player's frame rate four times a second for the first minute of a title. Only when it has seen a rate no mode has, and the number has then held on a real rate for 1.5 seconds, does it look at the screen. If a request is in place, tvOS is not switching and the screen's rate does not fit the title's (60 does not fit 23.976 or 25, and does fit 30 and 60), it asks for a rate no mode has and puts the player's request straight back. A title whose player makes one clean request is never touched. The Simulator has no display modes, so there it does nothing and proves nothing.
- Checked on the Apple TV on 2026-12-08, on a Release build with the debug report, on a test account, with a real Select on Play each time. Source: what tvOS reports to the app, the player's report and the fix's own debug notes. A 30 second download check from the Mac before and after every start read 110 to 161 Mbps, so none was a busy server.
  - The film, 5 starts of 5: the screen ended at 24 (the 23.976 Hz mode) with exactly one mode switch, 2.9 to 3.1 seconds long, starting 6.9 to 7.2 seconds after Select. The picture moved 1.0 to 1.5 seconds after Select. After Back the screen was at 60 again with no request left.
  - A Dolby Vision film and an SDR episode at 23.976, 2 starts each: one mode switch each, 6.3 and 2.9 to 3.0 seconds, made before the picture moved. The fix did nothing. Select to moving 7.5 and 7.6 seconds, and 4.6 and 4.8 seconds, no slower than the 8.1 and 5.5 seconds of 2026-12-07.
  - An episode at 29.97 frames a second: one mode switch of 3.0 seconds, the screen stayed in the 60 family and was not switched to 24. The fix did nothing.
  - A film at 25 frames a second: one mode switch of 3.0 seconds to 50. The fix did nothing.
  - Without the fix, same build and day: no mode switch and the screen stayed at 60.
- What is left. The film still plays its first 6 seconds at 60 Hz and then holds about 3 seconds for the switch. Other titles switch before the picture moves. That goes away only when the player library asks once, with the file's own rate. The pair of requests was tried on an SDR film only. The request for a rate no mode has describes an SDR picture, and it has not been tried while an HDR or Dolby Vision title plays, because no such title here makes the player's number creep.

### How many channels tvOS sends

Found on the Apple TV on 2026-12-04 while the twenty format samples were started with real presses. **Nobody listened.** The figures are what tvOS reports for its sound output and what the player reports about itself.

The MPV player hands AC-3 and E-AC-3 to Apple's own player whole. That player sets how many channels tvOS sends: 2 for the mono AC-3 episode, 6 for 5.1 and 8 for E-AC-3 with Atmos. Every other format is decoded in the app to PCM: AAC, DTS, DTS-HD, TrueHD, Opus and FLAC. For those nothing asked tvOS for a channel count. Upstream runs the audio session itself and tells MPV to leave it alone, and upstream's session code sets no count. So tvOS kept whatever the last Dolby title had left.

| Title, on the build before the fix | What had played before | tvOS sent |
| --- | --- | --- |
| Episode, AAC stereo | An E-AC-3 5.1 episode | 6 channels |
| Episode, FLAC 5.1 | The mono AC-3 episode | 2 channels |
| Film, 2160p SDR, AAC 5.1 | The mono AC-3 episode, two titles earlier | 2 channels |
| Film, 2160p HDR10, TrueHD Atmos 7.1 | Nothing. The Apple TV had just restarted | 2 channels |
| Film, 2160p HDR10, TrueHD Atmos 7.1 | An E-AC-3 7.1 film | 8 channels |

The player reported 5.1 or 7.1 PCM each time. It was tvOS that had fewer channels open.

`GratisAudioChannels` now asks tvOS for the track's channel count when the MPV player reports sound it decodes itself, up to the most the output can carry. Dolby sound is left to Apple's player as before. It is one line in `MPVMediaPlayer.swift` and it only runs on Apple TV.

On the build with the fix, nine titles were started one after another with a real Select on Play, eleven starts in all, in an order that put a different channel count before each.

| Title | Came after | tvOS was asked for | tvOS sent |
| --- | --- | --- | --- |
| AAC stereo | E-AC-3 5.1 | 2 | 2 |
| AC-3 mono, Dolby | AAC stereo | nothing | 2 |
| AAC 5.1 | AC-3 mono | 6 | 6 |
| E-AC-3 Atmos, Dolby | AAC 5.1 | nothing | 8 |
| DTS 5.1 | E-AC-3 Atmos | 6 | 6 |
| FLAC 5.1 | DTS 5.1 | 6 | 6 |
| Opus 7.1 | FLAC 5.1 | 8 | 8 |
| E-AC-3 5.1, Dolby | Opus 7.1 | nothing | 6 |
| TrueHD Atmos 7.1 | AC-3 mono | 8 | 8 |

On every one the position kept step with the clock over the 5 seconds measured, the player reported no error, and the sound to picture drift was under a ten thousandth of a second.

What this does not show. The figure is the audio session's output channel count. tvOS also lists the output's channels by name, and that list trailed one title behind on both builds, so it was not used. What a receiver displays for any of these is not known.

### Subtitles

The account's server settings are subtitle mode Always with English preferred. The server's default subtitle for 4250 of 4253 items is an English track. The other three episodes have no subtitle tracks. All 17 samples that played started with the server's default English track selected. Text tracks are read from the file or fetched as a side file. PGS on a transcode is burned in by the server.

Upstream let two things replace the server's choice. The next episode inherited the previous episode's track, and the Apple TV caption settings could pick another one. Gratis turns both off in `GratisPlayback.subtitlesFollowServer`. A track picked in the player still applies to the item being watched.

#### Out of line or missing

Found by Daylin on TestFlight build 1 on 2026-12-05: subtitles out of line or missing. The note did not say whether out of line meant late against the speech or in the wrong place on the screen, so both were looked at in the Simulator on 2026-12-06.

**Timing.** A debug build now keeps a log of every change of the subtitle text on screen, with the player's position at that moment (`GratisDebugSubtitleLog`). On request it also reads every line of the selected track from the file. A line that is on time arrives at a position equal to its start in the file. The picture is drawn on the next frame, so one frame, 42 ms at 23.976 frames a second, is the least it can be.

One episode, H.264 1080p at 23.976 with two English text tracks inside the file, direct play unless a row says otherwise. Every row was driven with real remote presses. Source for every number: the player's report.

| What was done | Lines shown | Late at their start, median and worst | Over 100 ms late | Played through and never shown |
| --- | --- | --- | --- | --- |
| Nothing, about two minutes of dialogue | 33 | 40 ms, 41 ms | 0 | Not counted on that build |
| Three Rights, two Lefts and four quick Rights on the progress bar | 16, and 3 more joined part way | 41 ms, 82 ms | 0 | 0 |
| Pause for 6 seconds and resume, four times | 15 | 40 ms, 41 ms | 0 | 0 |
| Controls up with Select, down with Back, up again and left to time out, three times | 23 | 41 ms, 41 ms | 0 | 0 |
| Select on Skip Intro, 36 to 98 seconds | 18 | 40 ms, 41 ms | 0 | 0 |
| Subtitles Off then On in the player's menu, three times | 47, and 2 more joined part way | 41 ms, 82 ms | 0 | 0 while they were on |
| Home for 10 seconds, back to the app, Play/Pause | 14 | 41 ms, 41 ms | 0 | 0 |
| 1.5 Mbps picked in the player's menu, which makes the server transcode | 20, and 1 more joined part way | 4 ms, 41 ms | 0 | 0 |
| The episode ran out and the next one started by itself | 29 | 40 ms, 83 ms | 0 | 0 |

- Joined part way means the picture landed inside a line that was already running, after a jump, a quality change or On in the menu. Each of those six lines came up at the landing. The 10 Hz position trace cannot time that more finely than 0.1 seconds.
- The third On in the menu fell between lines, and the next line came at its start.
- The next episode started with the server's English track selected.
- Sound against picture at each of those moments, as the player measures it: 22 ms at worst right after the quality change, 12 ms at worst right after a jump, 0.1 ms or less in every other row.
- The first row is a run from earlier the same day, on a build whose log could not yet mark where a run began, so lines never shown were not counted for it.

A transcode could still show the picture shifted against the position the player reports, and then every line would be out of line with the speech while these numbers looked perfect. So the picture's hard cuts were timed against the player's clock, from screen captures a third of a second apart, over the same 45 seconds in direct play, in the transcode right after the quality change and in the transcode after a jump back. The same 12 cuts fell at the same positions in all three: the median difference was 0.00 seconds and the largest 0.22 seconds, which is inside the gap between captures [captures for the cuts, the player's report for the positions].

So in the Simulator the lines are on time and none is dropped, in direct play and in an H.264 transcode. Nothing was changed about timing.

**Place on the screen.** Two faults were found here, and both are fixed in `GratisSubtitles`.

| Fault | Cause | What Gratis does |
| --- | --- | --- |
| With the controls up, a line sat under the progress bar and its times, dimmed by the shade behind the controls [capture] | Upstream draws the lines at the bottom of the screen whatever else is on it | The lines move up above the controls while the controls are up and back down when they leave, as in Apple's player. With only the progress bar up they stop a quarter of the screen from the bottom, with the full controls 31 percent. Lines that carry a position of their own are left where the file puts them. Apple TV only [two captures] |
| A track picked in the player's menu while subtitles were off showed nothing | Upstream keeps on or off apart from which track. The pick was stored and nothing was turned on | Picking a track turns subtitles on. Run with real presses: Off, then the second track picked, the player selected that track and 11 of its 11 lines were shown on time [the player's report] |

**Not checked.** None of this has run on the Apple TV. A transcode there is made for the Apple TV's own abilities and may differ from the Simulator's. Picture subtitles, PGS, are drawn by the player or burned in by the server and do not pass through the log. A side file fetched from the server was only seen in the transcode row. How a line reads against the speech to a person is not something a tool here can know.

**Also seen.** The player's menu does not open on the same row each time: once on Playback speed, later on Audio. And its button has no spoken name. Both are for the audit.

### Picture quality

Found by Daylin on TestFlight build 1 on 2026-12-05: quality kept going back to Auto. He wants Maximum, always.

The cause was in the app. The setting defaulted to Auto, and a quality picked in the player or on a title's page only lasted for that one playback. Episodes that followed in the same run kept it, so it sometimes seemed to stick. The next title started from the setting again, which was still Auto.

What Gratis does now, in `GratisQuality`.

- The setting defaults to Maximum.
- A quality picked in the player's menu or on a title's page is saved as the setting, the same one the Settings page changes. Every later title uses it until it is changed again. A pick on a music item is not saved, because music has its own lower list.
- On the first start of a build with this change, a stored Auto becomes Maximum, once for each user. Auto can still be chosen afterwards and is then kept.
- Maximum sends the server a limit of 360 Mbps and runs no speed test, so the server sends every file as it is when the device can play it. Only Auto runs the test.
- Maximum is first in the list. The list opens with focus on its first entry, which used to be Auto, so one stray Select picked Auto.

Checked in the Simulator on 2026-12-06 with real remote presses. Source for each line is in brackets.

| Check | Result |
| --- | --- |
| Auto stored in the user's settings, then the new build started | The stored value became 360000000 and the once only flag was set [the app's settings file] |
| Playback menu on a film's page | Playback quality reads Maximum [capture] |
| 1.5 Mbps picked on that page, then a second film's page opened after a restart | The setting file held 1500000 and the second film's page read 1.5 Mbps [the app's settings file, capture] |
| The second film played, the player's menu opened | Playback quality read 1.5 Mbps [capture] |
| Maximum picked in the player | The setting file held 360000000 and the stream was asked for again [the app's settings file, the player's report] |

Not checked yet: the Release build installed over build 1 on the Apple TV, three titles after a restart, and that P1 to P4 direct play.

### Smart Maximum

Approved on 2026-12-15, to start after the store items. Built on 2026-12-18 on the branch `gratis/smart-maximum` from main `0c14fc2b`. The gentler step down, recovery and HEVC first were added on 2026-12-21 after the review of 2026-12-18, and the five tests passed on the Apple TV the same day (below).

The goal: playback never keeps stopping and starting on a connection that cannot carry the file, and nobody has to open Settings to stop it. Maximum stays the default and keeps its meaning, the file as it is whenever the connection carries it. Quality drops only when the stream is actually stalling.

The code is in `Shared/Gratis/Playback/SmartMaximum`.

- `GratisSmartMaximumRules.swift` holds every rule and number, in Foundation only, so they are tested on the Mac by `Tools/Gratis/SmartMaximumRulesTest.swift` (67 checks since 2026-12-21).
- `GratisSmartMaximum.swift` is one per playback session. It counts rebuffers on both players and steps down.
- `GratisQualityCap.swift` gives the cap for each resolve, and runs Auto's speed test.
- `GratisStreamCheck.swift` logs the kind of stream. Debug builds also log a transcode's master playlist CODECS, and take `-GratisDebugStreamBase http://<host>:<port>`, which sends the stream, and nothing else, to a relay on the Mac with the same path and query. The relay forwards it to the server and can slow it down, so a test can make playback stall for real without changing the server, the network or any tvOS setting.

#### Stall step down (Maximum and Auto)

- A rebuffer is the player waiting for data while it wants to play. With MPV that is `paused-for-cache`, and `cache-buffering-state` is its resume progress. With AVPlayer it is waiting to minimise stalls, the item's `playbackStalledNotification`, or `isPlaybackLikelyToKeepUp` false while the player wants to play and is not playing.
- A rebuffer counts only after playback has started. The first load is never counted. Waiting within 4 s of a load (a quality change included), of a seek, or of a new stream's first frame is not counted, and a wait that goes on past those 4 s is counted from their end. A seek drops a rebuffer under way. Each one is timed until playback resumes. The 4 s after a first frame were added after the Simulator run on 2026-12-18: a fresh transcode waited 2.4 s once more just after its first frame, and that was counted as a stall.
- One rebuffer of 2.5 s steps down as soon as it reaches 2.5 s, without waiting for it to end. Two rebuffers of 0.7 s or more within 2 minutes also step down. There is at most one step down every 30 s.
- The new ceiling is the lower of 60 percent of what was playing and 75 percent of the measured throughput, and never below 1.5 Mbps. What was playing is the cap sent, or the source's own bitrate if that is lower. The throughput is MPV's cache input rate (raw-input-rate, the average over the last 10 s) or AVPlayer's access log `observedBitrate`.
- Since 2026-12-21 one step down never sets the ceiling below half of what was playing: the result above is raised to that half if it came out lower. A link that is still too slow stalls again, and the next step down can come 30 s later. Approved in the review of 2026-12-18, the same rule as the Android TV app. Ocean Waves on Friday's 2.5 Mbps relay would now go to 4.15 Mbps first, not 1.9.
- The ceiling is stored with its time in UserDefaults, for this device, and applies to every title for 12 hours, then expires. Since 2026-12-21 it also keeps the time of the last stall (the step down, or any counted rebuffer of 0.7 s or more since) and what was playing at its first step down. A title starts at the lower of the setting and a live ceiling. Debug builds can shorten the 12 hours with `-GratisCeilingLifetimeSeconds <n>`, `-GratisDebugClearCeiling YES` removes a stored ceiling (and since 2026-12-21 the kept speed test results), and `-GratisDebugSetCeiling <bits per second>` stores one, once per run, the first time home, a title's page or a resolve asks. A test can then start clean, get a transcode at a known cap, and leave nothing behind.
- The step down resolves the current item again at the current position, through `MediaSession.gratisStepDown()`, the same path as a quality pick in the player. The setting is not changed, so the player's menu still reads Maximum or Auto. The player shows "Adjusting picture quality to keep playback smooth". Since 2026-12-21 the note stays up until the new stream plays, 20 s at most, and the log says how long the new stream took from the step down and from the start of the stall.

#### Recovery (since 2026-12-21)

- When a ceiling is live and its last stall was an hour or more ago, the background speed test runs on the home page and a title's page, in Maximum too, with nothing playing and no test under 15 minutes old.
- If 70 percent of the measured speed is above 1.25 times the ceiling (the ceiling's next step up), the ceiling goes up to that 70 percent, or is cleared when that reaches what was playing at the first step down. A raised ceiling keeps its time set, so the 12 hours are not extended.
- Debug builds can shorten the hour with `-GratisCeilingRecoveryWaitSeconds <n>` and the 15 minutes with `-GratisSpeedTestFreshSeconds <n>`. With `-GratisDebugStreamBase` the speed test goes through the relay too, so it measures the link the stream gets. A ceiling stored with `-GratisDebugSetCeiling` has no "what was playing", so a recovery raises it and never clears it.
- A quality the user picked (anything other than Maximum or Auto) is respected: rebuffers are logged, nothing steps down.
- Every counted rebuffer, every step down with its numbers, and the cap of every resolve go to the app's log as notices starting `Smart Maximum:`. They hold no address and no credential, and they can be read back from the device, from the log store or Settings, Logs.
- Since 2026-12-21 each speed test, first frame, rebuffer and step down line also says the link the device is on (Ethernet, Wi-Fi, cellular, other link, no network), from Network's path monitor (`GratisNetworkLink.swift`). Nothing on the Mac can read that from the Apple TV, so the app's log is the record.

#### Auto, fixed (still second in the list)

- One test is 500 KB to open the connection (not timed), then 8 MB timed. Auto uses 70 percent of the result, and a test alone never caps below 8 Mbps. Upstream timed one request of the chosen size and used all of it.
- Results are kept for this device. Auto uses the better of the last two from the past 3 hours.
- Play does not test when a result under 15 minutes old exists. The test runs in the background when the home page or a title's page appears, with Auto chosen and nothing playing. Starting a title cancels a background test, so it never competes with a stream that is starting. Each result also keeps the speed measured, for the recovery above.
- On iPhone and iPad the home page runs the background test too since 2026-12-21, through `TabItem.gratisPhoneHome`.

#### Checked in the Simulator on 2026-12-18 (not on the Apple TV)

Debug build, tvOS Simulator, the test account, real presses from the XCUIRemote runner for closing the player. The stream went through the relay on the Mac; nothing on the server was changed.

- Ocean Waves, an 8.3 Mbps H.264 file, at Maximum: the file as it is. With the relay held at 2.5 Mbps it stalled and stepped down once, 20 to 28 s after the throttle began, to a ceiling of 1.9 Mbps (75 percent of the 2.5 Mbps measured). It came back at the same point (1,542.8 s before, 1,543.8 s after, about 12 s later) as a 1.9 Mbps transcode and played on for a minute at 2.5 Mbps without another counted stall. The note showed.
- The next title, Mission: Impossible (a 15.6 Mbps file), started at the 1.9 Mbps ceiling, as a transcode.
- Launched with `-GratisCeilingLifetimeSeconds 300`, the 8 minute old ceiling had expired: Maximum, the file as it is.
- Transcodes played by MPV arrive as H.264 (`avc1`), not HEVC. Upstream's MPV transcoding profile lists H.264 before HEVC, and the server encodes the first codec it can. The AVPlayer profile already lists HEVC first when the device supports it. HEVC first for MPV was approved in the review of 2026-12-18 and made on 2026-12-21.
- The note is up for 2 s, the player's toast time. The reload after a step down took about 12 s in the Simulator.

#### Apple TV, 2026-12-21: the five tests passed

Debug twin (Release with DEBUG) of `c2b95f98`, the test account, Maximum, Format 4K SDR with Match Dynamic Range and Match Frame Rate on. Every press a real press from the press runner (closing the player and the user switch). The forced stall used the throttling relay on the Mac; nothing on the server, the network or tvOS was changed. Sources: the app's own log and debug status [player], the server's session list read as the test account [server], captures [capture].

1. **Direct play untouched.** Back to the Future Part II (a 45.6 Mbps HEVC file) from 600 s: cap 360 Mbps with no ceiling, the file as it is, the server reported DirectPlay, no step down, no counted rebuffer, 177.3 s played in 180 s.
2. **Forced stall.** Ocean Waves (an 8.3 Mbps H.264 file) from 900 s through the relay, then the relay at 2.5 Mbps: one step down 28.8 s after the throttle, 2.6 s after the stall began, to 4.2 Mbps (the half floor; Friday's rule gave 1.9). Back at the same point (946.7 s before, 949.0 s after) as an HEVC transcode of 4.3 Mbps, and no second step down in the next 60 s with the relay at 6 Mbps. The note was on screen at the step down, still on 11.7 s later with the new picture showing, and gone 6 s after the new stream played [capture].
   - From the stall to the new stream playing took 16.7 s: 2.6 s to the step down (the rule), 0.2 s for the server's answer, then 13.9 s to the first frame. Where it went, from the relay's log: the media playlist (`main.m3u8`) of this long title is 1.26 MB and took 3.4 s, mostly at 2.5 Mbps; the server took 2.7 s to its first byte of the init segment (starting the transcode at the start of the film); MPV read segment 0, then sought to segment 315, and the server took 3.3 s more (starting the transcode again at 948 s) and 1.9 s to send it; MPV then fetched one more segment before its first frame. About 6 s of it is the server starting a transcode twice, about 8 s is the player and the slow link.
3. **The next title at the ceiling, then recovery.** Launched with `-GratisCeilingRecoveryWaitSeconds 90 -GratisSpeedTestFreshSeconds 30`. Mission: Impossible (a 15.6 Mbps file) started at the learned 4.2 Mbps ceiling as an HEVC transcode. With the relay still at 2.5 Mbps, the home page's background test measured 2.4 Mbps and kept the ceiling (70 percent is 1.7 Mbps, the next step up needs over 5.2). With the relay at full speed, the next test measured 137.8 Mbps and cleared the ceiling, and Mission: Impossible then played as the file as it is (DirectPlay).
4. **HEVC.** Mission: Impossible at an 8 Mbps ceiling, four runs alternating: with HEVC first the server transcoded to HEVC (`hvc1.1.4.L120.B0`), with `-GratisDebugH264First YES` to H.264 (`avc1.640029`), both in software. From the load to the first frame: HEVC 7.4 and 7.2 s (mean 7.30), H.264 7.6 and 7.4 s (mean 7.50). HEVC is no slower.
5. **Dolby Digital Plus 7.1 through a transcode.** Transformers from 600 s at an 8 Mbps ceiling: an HEVC transcode (`hvc1.2.4.L150.B0`) with the E-AC-3 8 channel track copied into fMP4, played by MPV. 177.4 s played in 180 s with no stretch where it said playing and did not move. No `maxAudioChannels` change needed.

Cleanup: a launch with `-GratisDebugClearCeiling YES` logged the ceiling and the speed test results cleared, and the app's preferences read from the device held no Smart Maximum key.

### One transcode start at a resume point

Added 2026-12-21 in `Shared/Gratis/Playback/GratisTranscodeStart.swift`. Before it, every MPV transcode started past the beginning (a resume, and every Smart Maximum step down) started the server's transcode twice. Read from the sources, not guessed:

- FFmpeg n9.0.2 `libavformat/hls.c`: a finished (VOD) playlist always opens at its first listed segment (`select_cur_seq_no`, `cur_timestamp` is unset at open), reading the `EXT-X-MAP` init and then that segment. `EXT-X-START`, `prefer_x_start` and `live_start_index` apply only to live playlists. mpv 0.41.0 opens the demuxer fully and only then seeks to `start` (`player/loadfile.c`).
- Jellyfin 12.4 `DynamicHlsController.GetDynamicSegment`: an init (`-1.mp4`) that is not on disk starts ffmpeg at segment 0. A segment more than 24 / 3 = 8 past the running transcode, or behind it, kills it and starts again there. The media playlist always lists the title from 0 and has no start parameter.
- So MPV asked for `-1.mp4` (start 1, at 0), `0.mp4`, then the segment at the resume point (start 2). This morning's slow link run spent 2.7 s on the first start and 3.3 s on the second.

What Gratis does now, for the MPV player and a Jellyfin HLS transcode that starts past the first segment:

1. The app reads the master and media playlists itself and asks the server for the segment that holds the start. That one request starts the transcode there. The media playlist lists every segment with its full query, about 1.2 MB for a film, so the app reads it as it arrives and asks for the segment as soon as its line is in, while the rest is still on its way (added the same day after the Apple TV runs below). Jellyfin answers once the segment and the next one are written, and the app drops the answer after its headers.
2. The app's requests carry MPV's own User-Agent (`libmpv`). Jellyfin names a transcode's files from the media path, the User-Agent, the device and the play session (`StreamingHelpers.GetOutputFilePath`). The first try sent the app's own User-Agent and the server ran two separate transcodes.
3. The app writes a copy of the media playlist that starts at that segment (`EXT-X-MEDIA-SEQUENCE` set to it, every address made absolute) and MPV opens the copy, with `rebase-start-time=no` so MPV keeps the title's clock and `demuxer-lavf-o=protocol_whitelist=[file,http,https,tcp,tls,crypto,data]` because FFmpeg limits a local playlist to local files otherwise. Both options go back to MPV's defaults before anything else is opened.
4. MPV's first requests are the init, on disk from that transcode, and the segment the app asked for. Nothing starts twice.
5. Since 2026-12-23 the copy is played with `cache=yes`. MPV takes a copy on disk for a local file and would otherwise read only a second ahead.

What changes for the person watching: playback starts at the start of that segment, up to 3 s before the saved position. A seek to before the copy's first segment loads the stream again at that point (`MediaSession.gratisReload(at:)`), which starts the transcode there once, as such a seek did before. The duration MPV reports counts from the copy's start, so the player adds the copy's start to it. If any step fails, the app logs why and MPV opens the server's master playlist as before. Direct play and starts from the beginning are unchanged. The app logs one line per prepared copy: `Transcode start: list from segment N at T s for a start at S s`, with the playlist and answer times. A debug launch with `-GratisDebugTranscodeStartOff YES` turns it off, to compare the two in one build.

Checked in the tvOS Simulator (debug build, through the test relay at full speed, real presses from the XCUIRemote runner) [relay log, player's report]:

- Ocean Waves resumed at 900 s: requests master, main, `299.mp4` (the app's, 2.84 s to the first byte), then MPV's `-1.mp4` and `299.mp4` from disk in 0.02 s each. Playing at 897.9 s, the start of segment 299. Duration 4,344.7 s (the title's, not the copy's 3,447 s).
- A Left press (a 15 s jump back) from about 905 s to 890.7 s, before the copy's start: loaded again from segment 296 at 888.9 s, one start of 2.84 s.
- Subtitles on the copy: Ocean Waves' English SubRip (External), 11 lines at their start with a median of +0 ms, none missed. 22 Jump Street's English SubRip at 1,200 s: 19 lines, median +40 ms at the start of a line, none missed, the same +40 ms as the same run with the change off.
- Transformers from 600 s at an 8 Mbps ceiling: the 8 channel E-AC-3 track listed and playing (source 7.1, sent as `spdif-eac3`), one start of 7.94 s. 22 Jump Street's six subtitle tracks listed (SubRip External, PGS Encode).
- 22 Jump Street from 1,200 s at full speed: first frame 9.3 s after the load began with the change and 12.2 s with it off.

On the Apple TV on 2026-12-21 (a Release build with debug hooks of each commit, Ocean Waves from 900 s in direct play through the test relay, throttled to 2.5 Mbps until Smart Maximum stepped down and then 6 Mbps, three runs each, real presses from the XCUIRemote runner) [relay log, player's report, server's session]:

- First version, the playlist read in full and then the segment asked for: one transcode start in every run, stall to playing 12.67, 12.28 and 13.64 s, against 16.7 s with two starts that morning. The session stops the old direct-play stream only once the next item is resolved, so it kept downloading for 5 to 8 s and the 1.26 MB media playlist took 4.0 to 5.4 s on the shared link.
- Tried and taken out the same day: holding the old stream's reads (its `demuxer-max-bytes` set to 1 byte). MPV stopped reading, but the TV's receive buffer, grown during the full-speed start, went on taking about 4 MB, so the playlist still took 4.5 to 5.1 s (13.02 and 12.44 s). Closing the old stream earlier would free the link, but closing it takes the display request back.
- This version, the segment asked for while the playlist arrives: one start in every run, 9.79, 10.62 and 10.13 s. The app asked for segment 315 1.8 to 2.2 s into the playlist download, and the old stream closed 5.1 to 5.8 s after the step down.
- For comparison, on the home link with no relay: Mission: Impossible at an 8 Mbps ceiling (an HEVC transcode) reached its first frame 3.7 to 3.9 s after the load began, three times from 0 and three times from 300 s.

### The step down checked during the reload

Added 2026-12-22 (Daylin's decision of 2026-12-21), changed 2026-12-23. The first step down after a stall keeps the half floor. On 2026-12-21 at 2.5 Mbps that first step, to 4.2 Mbps, did not hold: two more stops and a second step 30 s later. So the new stream's first two segments are timed, and a stream the link cannot carry is replaced at once. Since 2026-12-23 that is decided before any of it is shown.

**The rule**

1. After a stall's step down the new stream is held: MPV opens nothing until the stream's first segment is on the device (`GratisHeldSegment`). The app downloads that segment itself, with the request `GratisTranscodeStart` already made for it, and hands MPV the file in the playlist copy.
2. The segment is timed from its first byte (`GratisFirstSegment`), so the server's transcode start does not count. If it is not in once 90 percent of its play time has passed, it has failed at that moment, without waiting for the rest.
3. Then the extra step is taken: 75 percent of the rate it was arriving at, never below 1.5 Mbps, and only if that is under the cap just sent. The new stream takes the held one's place before a frame of it was shown.
4. A segment that is in on time is played, and the second segment is timed from MPV's cache reports as before (`GratisReloadCheck`): too slow once 90 percent of its play time has passed without it. That too fails at its deadline.
5. At most one extra step for each stall. The stream after the extra step is held as well, but it plays however slowly its first segment came. A later stall can step down again 30 s after the extra step. The half floor, the recovery test after an hour and the 12 hour expiry are unchanged.
6. The note stays up until the final stream plays: MPV has shown a frame and plays without waiting, twice in a row a quarter of a second apart, with no check still running. Its 20 s limit starts again at the extra step.
7. Since 2026-12-24 a hold has a limit. A held stream whose first segment is not in 15 s after its hold began is released to the player, and the note comes down then. The stream after the extra step has 15 s of its own, from that step. See the hold's limit below.

MPV's cache end can stay at a segment's end for seconds after the next segment's bytes are in (seen on the Apple TV on 2026-12-22 with the link at full speed), so for the second segment the bytes added to the cache count too. Once playing, MPV drops the packets behind the play position, so only the rises from one report to the next are counted. MPV's reports cannot time the first segment: they come a whole segment at a time.

Only the MPV player is held and checked, and only when it opens the playlist copy (every step down past the first segment does). After a step down on Apple's player the log says the new stream is not timed. The rules are tested on the Mac by `Tools/Gratis/SmartMaximumRulesTest.swift`, with the Apple TV's own traces.

**The hold's limit**

Added 2026-12-24 (decided that day). `GratisHoldLimit` in the rules file, 15 s (`GratisSmartMaximumRules.holdLimit`).

Before it a hold had no limit of its own. The note came down after its 20 s, but MPV stayed on the waiting address with nothing to load. A first segment that kept coming a little at a time held the stream for as long as it came. One that stopped coming ended the hold only when the app's own requests timed out, 30 s without data each (`GratisTranscodeStart.request`).

The 15 s count from the start of each held stream's own hold, which is the step down that loads it. So after an extra step they start again at that step, as the note's 20 s do. The other reading, 15 s from the stall's first hold, is one line in the rule (`clockOrigin`).

At the limit Smart Maximum releases the hold (`GratisSmartMaximum.releaseHold`, `GratisTranscodeStart.releaseHold`):

- The note comes down at that moment.
- The app's own download of the segment is cancelled and nothing of it is kept.
- MPV is given the stream at once, the way it is given any stream, and leaves the waiting address in the same turn. With the playlists read it opens the playlist copy with the first segment at the server, as when a segment could not be held. With the playlists still on their way it opens the server's own playlist, as when the copy could not be prepared.
- No step down is taken, and the released stream is not timed, so no extra step follows from it. From there it is a stream like any other: the player shows its loading state, the stream plays if it arrives, and the player's error with Retry shows if MPV gives up on it.
- If the server has not yet answered the request for the stream itself, there is no address to give MPV. The note comes down, the hold is dropped, and that load goes on without one. MPV stays on the waiting address until the address is in or the request fails.

On the server, read from Jellyfin's source (`DynamicHlsController.GetDynamicSegment`, `TranscodeManager`) and not run: closing the app's request does not stop the transcode it started, and Jellyfin ends a transcode 60 s after its last request. When the server had answered that request, the init and the segment are on its disk, and MPV's requests start nothing. When it had not, MPV's request for the init can start the transcode at the beginning, and its request for the segment then starts it again at the right place. The server's own playlist starts it twice, as every resume did before 2026-12-21.

The player's Retry is its error alert, "Unable to load this item" with Retry and Close, shown when MPV reports that the load failed (`VideoPlayer.swift`, `MediaSession.playerDidFail`). On a connection that stays silent MPV gives up after its network timeout, 60 s by default, which Gratis does not change. The player has no shorter timer for a stream that does not arrive. The 8 s retry line of 2026-12-11 is on the home page only.

Measured on the Apple TV on 2026-12-24, with the controls hidden: from the release to the alert the screen is black with nothing on it, because the loading spinner is in the controls. When nothing answered at all the alert came 116 to 122 s after the release, about two of MPV's timeouts. When the connection answered and then sent no data, no alert came in the 156 s the test watched. A shorter timer of the player's own, or a loading mark that shows without the controls, would be new work.

The session now tells Smart Maximum when it stops or fails (`MediaSession.tearDown`), so the limit's timer and the note end with it. So does the timer of a held start. Read from the source, not seen: before this, that timer kept running after the player closed during a held start.

The log has `Smart Maximum: hold released after 15.0 s`, then `Smart Maximum: note taken down at the release of the hold`, then one `Transcode start:` line that says what MPV opens.

The rule is tested on the Mac by `Tools/Gratis/SmartMaximumRulesTest.swift`. On the Apple TV on 2026-12-24, in a debug build, with real remote presses and the test account, the limit was forced twice by stopping a relay at the extra step: once with the relay sending no data and once with the relay answering nothing. Both times the app's log has the release 15.0 s after the extra step, the note down in the same instant, the stream given to MPV 0.1 s later and no step after. After the alert and Close, the next title played in the same launch. A slow link that does not reach the limit behaved as before it: one extra step, the final stream playing 14.0 s after the stall began, no release. Not run in the Simulator, which has no remote input.

**The start of a held stream**

`GratisHeldStart`. MPV's sound output takes film ahead of the picture, 1.7 to 2 s of it. MPV calls its cache empty when that output has read it to the end, with 2 s of film still to play. It stops, drops the sound it had taken, which skips about 1.5 s of film, and starts again nearer the end of the cache. At 2.5 Mbps, with each 3 s segment in after 2.3 to 2.6 s, that made three stops in the first 12 s of a stream the link could carry. So at the start of a held stream MPV does not stop for its cache (`cache-pause`) until 5.5 s of film is in hand, the film has really run out, or 30 s have passed. If the first segment came so slowly that the next ones would be late, the stream waits a little before it plays (`GratisFirstSegment.startDelay`).

**The stream before it**

Two things went wrong between the old stream and the new one, both found on the Apple TV on 2026-12-23. `GratisReloadHandover.swift` has the fix for both: MPV is handed a waiting address, a port on this device that never answers, in the same turn of the main actor as it stops the old stream, and stops waiting in the same turn as it loads the new one.

- The paused old stream kept its connection, and the network's own buffers went on filling for 8 s. That took half of a 6 Mbps link and made the new stream's first segment look too slow. Now the old connection closes at the step down.
- The player library drops its display request when MPV is stopped, and the session waits a few turns between stopping one stream and loading the next. Gratis asked again 20 ms later. tvOS took the TV from 24 to 60 Hz and back to 24, two mode switches in a row and 6 s without a picture. In about half the runs tvOS also lost count of the two: its `isDisplayModeSwitchInProgress` stayed true. The library holds the picture while that is true, so **the film stood on its first frame, and so did every title after it, until Gratis was started again**. The library keeps its request while a stream loads, so with the waiting address there is no switch at all.

That freeze is in `main` up to 550c556b (2026-12-22), with every step down reload, and in TestFlight 1.1 (11). It was in 10 of 18 earlier step down runs on the Apple TV when their logs were read again, and 1 of 5 on the morning of 2026-12-23. 1.0 has no step down reload of this kind, but the session's own hand over between two titles is the same code, so the next episode there drops and remakes the request too. That has not been seen to freeze and was not tested.

This also corrects a result of 2026-12-22. The last slow link run of that day was reported as playing to the end. It did not: the position stood at 942.94 s for 299 s. The stop times of that day were measured to the first frame, and the picture moved only after the two mode switches.

**On the Apple TV, 2026-12-23** (debug build of 69fa51c6, 4K SDR, a 4K film past the point where a transcode starts, the link slowed by a relay on the Mac). Times are from the player's own report and the app's log, not from a person watching.

| Test | Stop | Extra steps | The note | After it |
| --- | --- | --- | --- | --- |
| Link falls to 2.5 Mbps and stays there | One, 13.60 s. On 2026-12-22 it was 24.8 s | One, 8.08 s after the stall began, before any frame | Up from 2.50 s to 14.11 s | No stop, 298.2 of 298.2 s of film |
| Link falls to 2.5 Mbps, then full speed from the step down | One, 5.81 s | None. The half floor held | Up from 2.50 s to 6.31 s | No stop, 59.8 of 59.7 s |
| Link falls to 2.5 Mbps, then 6 Mbps from the step down | One, 7.80 s | None | Up from 2.60 s to 10.10 s | No stop, 39.0 of 39.1 s |

In all three the display request was never dropped and tvOS made no mode switch during the reload. An episode was then played to its end with real presses, and the next one started by itself and played on.

A debug build logs each mode switch, and with `gratis.debug.displayLog` each change of the display request and the screen's rate (`GratisDebugDisplayLog.swift`).

### Segment data on the server

Segments come from the Intro Skipper plugin through the server's media segments API. The app only reads them. Nothing on the server was changed.

Sampled five episodes from every series and 62 films.

| What | Coverage in the sample |
| --- | --- |
| Episodes with an intro | 92 percent |
| Episodes with credits | 81 percent |
| Episodes with a recap | 9 percent |
| Episodes with no segments at all | 3 percent |
| Films with credits | 77 percent |
| Films with no segments | 23 percent |

Gaps on the server side. None of these can be fixed from the app.

- Recap detection from subtitles is off in the plugin, so few episodes have a recap.
- Specials are not analysed, so season 0 has no segments.
- Five series in the sample have no credits marker on any sampled episode and four more have it on fewer than half. Those episodes do not roll into the next one early. They play to the end and the next episode starts then.
- Some recaps overlap the intro. The app offers the segment that skips furthest, so one press clears both.
- A few items have two credits segments with a scene between them. The app skips each one once, so the scene plays.
- The server also has preview segments. The app does not offer Skip for them.

### How Skip behaves

- The button shows for 8 seconds when playback enters a segment. On Apple TV the playback controls cover it, so it comes up when they leave. That delays it at the start of an item opened by hand, because the player opens with its controls up.
- While the segment lasts, any remote press brings the button back for another 8 seconds. When nothing else is on screen, a Select, Up or Down press only brings the button back. Play/Pause, Left, Right and a touch also do their own job.
- On iPhone and iPad the button stays up for the whole segment. There is no remote to bring it back.
- Credits skip by themselves once. If the viewer seeks back into them they play, with Skip on offer.
- Back with the Skip button up and the controls hidden closes the player, as Back does at any other time with the controls hidden. The button does not trap the viewer. Seen on the Apple TV with the debug remote only.
- A pause keeps the button up for as long as the pause lasts. See How Skip behaves during a pause.
- While the picture plays, Left and Right jump 15 seconds whether or not the button has focus, and the button stays up. In upstream a focused button took the press and slid off the screen, so the first press of a jump was lost. A SwiftUI button with focus gets Left and Right before the player does, so the button's own move handler hands the press to the player with `gratisJump`. During a pause upstream's way is kept: the arrows push the button away and then move around the controls.
- With the button focused, Left jumps as the press goes down, not as it ends. Found on the Apple TV on 2026-12-04, the first day real presses ran there. Before the change such a Left brought up the progress bar and did not jump: one press in three in one run, two in two in another. Right always jumped. The Simulator never showed it. The likely cause, read from the code and not proven: the jump was made as the press ended, the press brings up the progress bar, which sits to the left of the button, and when the bar takes focus before the press ends the end of the press does not reach the code that jumps. Nothing sits to the right of the button, which fits Right never being lost. One press can still reach the player twice, as the press and as the move the button hands over, so the first to arrive claims the jump with `GratisPlayback.claimLeftJump()` and the other does nothing. Run on the Apple TV the same day with real presses and the player's own report: three Left presses with the button focused each jumped back once, by 14 to 15 seconds, and the whole Skip and Play/Pause sheet then passed, 17 results of 17.

### Focus stays in the player

The player is a full screen cover and the page behind it stays in the window. With the controls hidden and no Skip button, nothing in the player can take focus. tvOS is content with that most of the time, and presses reach the player with no focus at all. But when the focus engine goes looking, it finds nothing in the player and settles on a button of the page behind. Then Play/Pause does nothing, and Select presses that button behind the picture.

Seen in the Simulator on 2026-12-03 with real remote presses, on the build with the arrows fix: Right with the Skip button focused, then hands off until the button left. Focus was then on an episode card of the page behind, a Select press moved it to that page's Play button, and Play/Pause did not pause. Left once with the button gone and then hands off did not do it, so the stock build may be free of it. It was not looked for on a build without the arrows fix.

Two things were tried first and did not work. Switching off touch on the presenting view does not stop SwiftUI's buttons there from taking focus. And the player's `shouldUpdateFocus(in:)` is never asked about the move, so it cannot turn it down.

What works is `GratisPlayerFocusGuard`. While the player is up it holds a clear 8 point view that can take focus only when `gratisNothingCanTakeFocus` is true, and the player offers it as its preferred focus. Presses on it travel up to the player as they do with no focus. `GratisPlayback.focusStaysInPlayer` turns it off. The debug report's `measure.focus` says whether focus is inside the player and whether it is on the resting view.

### Focus in the player with the touch surface

Found by Daylin on TestFlight build 1 on 2026-12-05: in the player, focus flicks between the progress bar and the buttons with hardly any touch.

A press on the remote's ring is a press. A thumb moving on the touch surface is a swipe, and tvOS moves focus for a swipe with no press at all. Upstream's player was built around presses, and every check here before 2026-12-06 used presses. That is why this was not seen.

The layout, from captures: the round buttons sit above the progress bar and the Info and Chapters tabs sit below it. So Up from the bar goes to the buttons, Down from the buttons goes back to the bar, and Down from the bar opens the tabs. The brief of 2026-12-05 said Down for the buttons. The layout was left as it is.

**What presses do.** Proven in the Simulator on 2026-12-06 with real remote presses, on the build of this change. Source: the app's focus log (`GratisDebugFocusLog`, every focus change with its time, heading, where from and where to) merged with the press runner's own log of each press.

- While the controls are up, every focus change follows a press within a second and goes where the press pointed. Playing: 7 changes for 8 presses, the eighth press was Left at the end of the row. Paused inside a segment with the Skip button up: 7 changes, none without a press. The only changes with no press before them are the controls or the Skip button arriving or leaving.
- Left and Right on a button move along the buttons and never seek. At the end of the row the move finds nothing and nothing happens. The position moved only with play time.
- Left and Right seek only with the progress bar focused: 15 seconds a press, and four quick presses in half a second moved 60 seconds.
- One thing the app does move by itself: when Right pushes the Skip button away during a pause, focus passes over the first button and settles on the bar 0.15 seconds later. That is upstream's rule for where focus goes when the Skip button leaves.

So with presses the player already did what was asked. The faults are on the swipe side. Each was found by reading the code. The first two were also run with a debug launch flag, `-GratisDebugArrowsAsSwipes YES`, which hands Up and Down to the focus engine untouched, the way a swipe arrives.

| Fault | Cause | What `GratisPlayerTouch` does |
| --- | --- | --- |
| The player opened with focus on the picture fill button, so a first Select changed the fill | The buttons ask for focus first, and the bar cannot take focus until the stream can seek | Focus is asked onto the bar every 0.15 seconds until it holds, a viewer moves it, the controls leave or 12 seconds pass. Measured: on the bar 0.44 seconds after focus first landed, 1.7 seconds on a slower start [the app's focus log] |
| With only the progress bar up, a swipe up or down did nothing | The buttons are not on screen then, so the move finds nothing. Only a press brought them up | A move up or down that finds nothing brings the full controls up. The next one reaches the buttons. Run with the debug flag: Up with only the bar up brought the controls, and the next Up landed on the first button [the app's focus log] |
| The bar lost focus to the lightest touch | Its focus area was 14 points tall. The focus engine moves on as soon as a swipe leaves the focused thing | The focus area is 62 points tall, 24 more above and below. The bar is drawn as before [the focus engine's frame in the debug report] |
| The controls left while the thumb was still moving | Only a press or the first touch counted as the viewer being busy | A moving thumb keeps the controls up |
| A swipe towards the buttons could hide them | During a pause any pan that leaned sideways started a scrub, and a scrub hides the buttons until Select or Back | A pan starts a scrub only when it is twice as sideways as it is up or down. A scrub that ends within 2 seconds of where it began is dropped and the buttons come back |

The switch for all of it is `GratisPlayback.swipesWorkInPlayer`.

**Not checked.** Nothing about a real swipe. No tool on this Mac can make a touch on the Apple TV's remote: the press runner sends presses only. The last three rows of the table have not been run at all. Whether the flicking is gone can only be answered on the Apple TV by something that swipes. See For Daylin to decide.

**The M4 remote checks were run again** in the Simulator on this change, steps 1 to 14 with real presses: 16 of 17 passed. The one that did not is step 1.5, where the check reads the Skip button after the picture has already played past the end of the intro. The check is timed too tightly, the app did what it should [the player's report].

**A Play/Pause press is sometimes lost in the Simulator.** With the Skip button focused in its corner and the controls hidden, a Play/Pause press did nothing 3 times in about 75 presses on 2026-12-06, and a Back press did nothing once [the player's report]. In the two cases where the player's own press log was on, the press reached the player as began and then cancelled in the same instant [the player's press log]. One of those was with the new touch code switched off, 1 miss in 20 pauses, so this change did not bring it. Not yet counted on the Apple TV, where the M4 runs of 2026-12-04 did not show it. The loop that counts it is in the private device tools.

### How Play/Pause behaves

Daylin decided on 2026-12-03 that Gratis pauses on the first press. The Gratis Android TV app and Apple's own player do the same.

- With the controls hidden and the picture running, one Play/Pause press pauses and brings the controls up. Upstream brought the controls up and needed a second press to pause.
- With the controls up, a press pauses or resumes, as upstream does.
- With the controls hidden and the picture paused, a press resumes and brings the controls up, as upstream does. That state is reached by pausing and then pressing Back.
- The controls stay up for as long as the picture is paused. After a resume they leave after 10 seconds.
- The rule is `GratisPlayback.playPausePausesWithControlsHidden`. It is tvOS only. iPhone and iPad have no Play/Pause button on a remote.

Pausing inside an intro, a recap or credits has its own rules. See How Skip behaves during a pause.

Checked in the Simulator on 2026-12-03 with the debug remote and two screenshots.

Checked on the Apple TV the same day, on the build of `main` after pull request 6. **Nobody watched the TV or held the remote.** The presses were the debug remote, and the results are the player's report and screen captures.

- Controls hidden and playing, twice. One press paused. The position did not move in 13 seconds on the device clock and the controls were up. A capture shows the controls with the paused mark at 3:42. A second press resumed and the position ran in step with the clock.
- Paused, then Back to hide the controls. One press resumed and brought the controls up.
- Skip Intro up with focus, controls hidden. One press paused at 0:48 and brought the controls up. A capture shows the controls and no Skip button. Focus was on the progress bar. Up changed nothing on screen. Select resumed from 0:48 and did not skip. Ten seconds later the controls left and Skip Intro came back with focus, ink on acid in the capture. That was the behaviour before Skip during a pause was changed later the same day.

The debug remote calls the handler a real Play/Pause press reaches. It cannot show whether the system also sends the press somewhere else, so one press on the real remote still has to be tried. That is check 7 under Needs a person.

### How Skip behaves during a pause

Daylin decided on 2026-12-03 that the Apple TV matches the Gratis Android TV app. Before that the controls covered the Skip button during a pause and Select resumed without skipping.

- A pause inside an intro, a recap or credits keeps the Skip button on screen for as long as the pause lasts. It does not leave after 8 seconds.
- With the controls up, the button sits above them on the right and has focus. It is ink on acid, as it is everywhere it has focus.
- A pause with only the progress bar up, as just after a jump with Left or Right, brings the full controls up, so every pause inside a segment looks the same. Outside a segment such a pause leaves the progress bar as it is, which is upstream's behaviour.
- Select on it skips to the end of the segment, carries on playing and hides the controls.
- Play/Pause resumes without skipping. The controls stay for 10 seconds with focus on the progress bar, then leave, and the button comes back in its corner with focus if the segment is still running.
- Back during the pause hides the controls, as it always does. The picture stays paused and the button stays in its corner with focus. Select still skips and resumes.
- Left or Right on the focused button pushes it away, as upstream does. During the pause it then stays away, so the arrows can move around the controls. Focus goes to the progress bar.
- A pause outside a segment is unchanged. No button, and focus is on the progress bar.
- The rule is `GratisPlayback.skipStaysUpWhilePaused`. It is tvOS only. On iPhone and iPad the button is already up for the whole segment.

How it is built. The Apple TV controls draw a second copy of the Skip button above themselves. Only one copy draws at a time, and each has its own focus name so focus is tracked while one leaves and the other arrives. `gratisUpdateSkipFocus` asks for focus and checks again shortly after, because a button that is new on screen cannot take focus in the same pass.

Checked in the Simulator on 2026-12-03 with the debug remote and screenshots. The pause, Back, resume, Left then pause and outside a segment lines below passed there too. The film and Select with no pause were run on the Apple TV only.

Checked on the Apple TV the same day, on the build of each branch before it merged. The first branch was pull request 8. The second, pull request 9, added the pause with only the progress bar up, and every line below bar the film was run again on it and passed. **Nobody watched the TV or held the remote.** The presses were the debug remote, and the results are the player's report and screen captures.

- Skip Intro up with focus, controls hidden, then Play/Pause. Three times over the two builds. The picture paused, the controls came up, and Skip Intro was still offered with focus, under the focus name of the copy above the controls. Thirteen seconds later nothing had changed and the position had not moved. A capture shows the controls with the paused mark at 0:47 and Skip Intro above the round buttons on the right, ink on acid.
- Select then jumped from 0:47 to 1:37, past the end of the intro at 1:36. The picture played on in step with the clock and the controls were gone.
- Pause, then Back. The controls left, the picture stayed paused and Skip Intro stayed in its corner with focus for 11 seconds. A capture shows it there, ink on acid. Select jumped to 1:37 and played on.
- Pause, then Play/Pause. Playback carried on from the same place, the controls stayed with focus on the progress bar, and 10 seconds later they left and Skip Intro came back with focus.
- Left inside the intro, then Play/Pause while only the progress bar was up. The full controls came up with Skip Intro above them with focus. A capture shows it, paused at 0:50. Ten seconds later it was still there. Select jumped to 1:37 and played on. Before pull request 9 this left focus on the progress bar and Select resumed without skipping. That was found in the Simulator and never ran on the Apple TV.
- With no pause, Select on Skip Intro still jumped to 1:37.
- In a film's credits, Play/Pause paused with Skip Credits above the controls with focus. A capture shows it. Eleven seconds later it was still there. Play/Pause resumed.
- A pause outside a segment behaved as before. One press paused with focus on the progress bar and a second resumed.

Not checked.

- Anything with a real remote. The debug remote reads focus from the app and runs the action of the focused button. It does not press through the focus engine.
- Moving focus with the arrows during the pause. Down from the Skip button to the controls, Up back to it, and Left or Right pushing it away were not tried, because the debug remote cannot move focus.
- A recap. The intro and a film's credits were tried. A recap uses the same code.

### Playback froze after Skip and a jump back

Found in the Simulator on 2026-12-02 and repeated seven times across two series. Fixed in the Simulator the same day. Confirmed on a real Apple TV on 2026-12-03, both the freeze and the fix. See the end of this section.

1. Play an episode into its intro and press Skip Intro.
2. Within about ten seconds press Left once, so playback jumps back to before the point Skip landed on.
3. Playback ran up to the point Skip landed on and stopped there. The picture froze and the position stopped, while the player still reported playing, not buffering and not seeking.

A jump forward with Right got it moving again. Play/Pause did not.

The cause is inside MPV. Skip seeks straight to the end of the segment, which starts a new cached range there. The jump back starts another range just before it, MPV joins the two, and playback stalled at the join with more than 20 seconds buffered ahead. The 15 second jumps on Left and Right did not cause it by themselves, because they stay inside one range.

The fix is the MPV option `demuxer-seekable-cache=no`, set in `GratisPlayback.mpvOptions`. MPV then keeps one stretch of the file and has nothing to join. The cost is that a jump back reads from the server again instead of from memory. With the fix, the same steps were run three times in the Simulator, with one and with two jumps back, and playback carried on past the point each time. Jumps back and forward were also checked on a direct play episode and on a transcoded film, and credits still roll into the next episode.

The Skip button uses the same seek upstream's Skip button uses, so upstream 1.7.1 very likely has the freeze too. That was not checked on an upstream build.

On the Apple TV on 2026-12-03 the same steps were run with the debug remote and read from the player's report. Nobody was watching.

- The build without the fix froze in two of three tries. The position stopped just past the point Skip landed on and stayed there for more than 20 seconds while the player reported playing, with two cached ranges. The third try carried on.
- The build with the fix carried on past the point in three of three tries, and MPV reported no kept ranges.

## Home page

M5 work, closed on 2026-12-05 and merged to `main`. Four slices are built: the rows, the banner of spotlight titles, the banner's trailers, and a first draw that shows the top three rows before the rest. All have run in the Simulator and, driven from the Mac with real remote presses, on the real Apple TV. The M5 checks were run there on 2026-12-04, all but check 12. On 2026-12-05 check 12 passed and the whole run was repeated twice, the second time on the build that was merged. See Checked on the real Apple TV on 2026-12-05. Nobody watched the TV, listened to it or held the remote in any of it. What that leaves unknown is listed under each run and under Not checked.

### What it does

On Apple TV the Home tab asks the Gratis server's Home Screen Sections plugin which rows to draw for the account. iPhone and iPad do the same since 2026-12-26, in the layout of the Android TV app. This part is about Apple TV. See The home page on iPhone and iPad.

- The page is the banner, Continue Watching, Next Up, then the server's rows in the server's order, each titled with the server's title.
- Continue Watching and Next Up come from the app's own libraries, so they change as you watch. The server's own versions of those rows are skipped.
- Continue Watching is a plain landscape row. The stock full screen picture is not used.
- A row's cards are landscape or portrait as the server says. Every card the server sends is drawn. There is no cap.
- A row with no cards is left out. A row whose own request failed is left out and the rest are drawn.
- The server may list the same section more than once. The section name with its additional data is the identity, and a repeat of the same pair is dropped.
- Row ids are fixed, so a rebuild keeps each row where it is.
- The page background is plain ink, `#080A08`. The blurred picture upstream draws behind every tab is covered on this tab.
- The rows never wait for the banner's list.
- The first three rows are drawn with the page. The others are added one at a time once a card has focus, each followed by a short pause, and they are below the screen then. If no card takes focus they are added four seconds after the rows arrive. Only the first draw of the page is staged. See The first draw.
- A row card asks the server for a picture 380 points wide when it is landscape and 260 points wide when it is portrait. Upstream asks for 500 points for every card on Apple TV. The cards are 328 and 223 points wide, and 368 points for a landscape card with focus, measured in a screen capture of the Apple TV. The library grids still ask for 500, so a title seen in both places is fetched at two sizes.

### The banner

The banner is a row of wide cards on top of the page, one for each title on the server's Gratis Spotlight list. It is the list the web banner uses, a plain text file of item ids at `/web/avatars/list.txt`.

- The cards are in the order the server sent, repeats removed, fifteen at most.
- A card is the title's backdrop with ink fading in from the left, the title's logo, a line of facts in acid capitals and three lines of the synopsis. A title with no logo shows its name. The facts are the year, the star rating, the age rating and two genres.
- A title with no backdrop is left out.
- The focused card grows a little and gets the acid outline. There is no tilt. The next card shows at the right edge.
- The card with focus always rests with its left edge on the page margin, 60 points, whichever way focus came from, the first card and the last included. With focus it grows 24 points to each side, so its drawn edge is at 36. See Banner and library tiles.
- Select opens the title's page.
- The server shuffles the list on every request. So the list is read once and kept while the app runs, and the banner does not reorder itself. A new launch may start on a different card.
- The list is asked for alongside the rows and the rows do not wait for it. If the list is here when a set of rows arrives, the banner is drawn with that set. If it is late, that set is drawn with no banner for as long as it is held, and the banner joins at the next refresh. So a late list never moves the page under the viewer.
- When the banner joins a page that was showing without one, focus goes to its first card, as it does when the page first appears.
- The list and its titles have 12 seconds before the read gives up. A read that failed is tried again when the page is next built, not sooner than a minute. With no list, or nothing to draw from it, there is no banner and the rest of the page is drawn as usual.

### The trailers

The server keeps a trailer file beside each spotlight title. The banner card that focus rests on plays it.

- The trailer starts three seconds after focus rests on a card. It plays inside the card, cropped to fill it, over the still and under the text.
- The picture fades in over 0.7 seconds when its first frame is drawn. The synopsis fades out. The logo and the facts stay.
- It plays once, then the still and the synopsis fade back. It does not start again while focus stays on that card.
- Moving to another banner card stops it and starts that card's three seconds. Focus landing on anything outside the banner stops it. Focus being nowhere for a moment, as happens while rows load, does not.
- A title with no trailer file keeps its still. So does a trailer that fails. Nothing is shown to the viewer.
- Each title's trailer is asked for once and remembered while the app runs. So is having none.
- There is no sound. Only the picture track is played, so nothing is decoded for sound. A player that starts still makes the app's audio session active, and with the default category tvOS then stops sound from other apps. So the session is set to mix with other apps before each trailer, and music from another app keeps playing. Found and fixed on the Apple TV on 2026-12-04.
- tvOS has a switch for video previews under Accessibility, Motion. When it is off, or Reduce Motion is on, the banner shows stills only. The two are read each time focus rests on a card. The app also listens for tvOS saying either changed: a trailer that is playing stops at once, and a card that kept focus while previews were off starts its three seconds.
- The trailer never asks the television to change its mode. It is a bare player layer, not the main player.
- It is not a Now Playing item, it does not answer the remote's Play/Pause, and it does not keep the television awake.
- There is one player. It is made on first use and let go when the home page goes away, when the main player opens and when the app leaves the foreground, so the decoder is free before a film starts. When the main player closes or the app comes back, a card that kept focus starts its three seconds again.

### Where focus starts

When the home page appears, focus is on the first banner card, and that card's three seconds start. With no banner it is on the first card of the first row. That holds after a slow start too.

Two things make it so.

- On Apple TV the tab layout defaults to tabs across the top. The loading spinner holds focus while the rows load and focus drops onto the page when the rows show. With upstream's default, the side menu, tvOS opens the menu at launch and keeps focus on it for 10 to 13 seconds, and nothing the app can do moves focus off it. Nine ways were tried on 2026-12-03 and none worked: focus state on a row and on a banner card, asking the root and the page for a focus update, switching the menu's list off, hiding the tab bar, telling the menu its Home row was chosen, an accessibility activate on that row, and a default focus preference at launch. The side menu is still there in Settings, Customize, Layout. With it chosen, focus reaches the first card when tvOS closes the menu.
- A row's heading is a button that opens the row as a library. After a slow start with no banner, tvOS picked the first row's heading. So on this page a heading cannot take focus until a card has it. From then on it can, and the remote reaches a heading by going up from its row. When focus leaves the page headings are switched off again, so coming back lands on a card too. A heading that cannot take focus looks the same as one that can. A page or the player opened from the home page is the exception. On Apple TV those are presented over the home page, and headings stay on while one is up, so Back gives focus to the heading or the card it was opened from. With headings off, Back from a row's own page put focus on a card of the row above.
- The Continue Watching heading is the one heading that is never a button on Apple TV. Daylin decided on 2026-12-04 that Up from a Continue Watching card goes straight to the banner in one press, the same as Down from the banner lands on a Continue Watching card. So that heading is plain text there and cannot take focus. Every other heading stays a button, because it opens its full row. On iPhone and iPad the Continue Watching heading is still a button.
- After a film and Back, focus returns to the card the film was started from. Daylin decided this on 2026-12-04. Watching a title changes Continue Watching, so the page rebuilds its rows when the player closes, and the focus engine could then settle somewhere else, often on the banner. The home page remembers which card had focus when a page or the player covered it. When the home page shows again that card is asked to take focus, and asked again if a rebuild takes focus away, for five seconds. A press that moves focus ends this at once, so the viewer is never pulled back. tvOS reports a direction for a focus move made with the remote and none for one made by the app or a rebuild, and that is how the two are told apart. A row card is known by its title and its row. The asking lasts twenty seconds, because a row can change a few seconds after the page is back.
- When the card focus left is gone, such as an episode watched to its end, which leaves Continue Watching, focus goes to the card now in the same place in the same row: the one that moved into its place, or the row's new last card if it was the last. If the row itself is gone, focus goes to the first card of the row now in its place. A row card never sends focus to the banner. Daylin decided on 2026-12-07 that rows keep their place, and on 2026-12-13 that a jump to the top is not acceptable. Place means the card's position in the row when the page was covered, so a card added to the front of the row in the meantime shifts which card that is. A card that is not drawn, such as one scrolled out of its row, cannot take focus, and then focus stays where tvOS put it. Checked in the Simulator on 2026-12-13 (`gratis/h2-focus-place`), as the test account: Flesh Is Weak, the first Continue Watching card, played to its end; after Back focus was on You Can See Everything, the card now first, from 3 s to 25 s, after one ask. Real remote presses, the app's own report and a capture. Not yet on the Apple TV.

The default only applies where no layout has been chosen. An Apple TV on which the layout was set by hand keeps that choice.

### The first draw

Built on 2026-12-05 on the branch `gratis/m5-home-speed`, on top of `gratis/m5-home`, and merged with it. Checked in the Simulator and on the real Apple TV that day. See On the Apple TV below.

Why. With every row drawn at once, a banner card on the Apple TV first had focus about three seconds after the rows were handed to the page, and nothing responded before that. See When the page is up under Checked on the real Apple TV on 2026-12-05. The page is a plain stack of every row, about nineteen, and each row builds its cards whether it is on screen or not. That is one pass on the main thread, and tvOS cannot move focus off the loading spinner until it ends. The trailer's three seconds only start when focus rests, so the first trailer was that much later too. The cause is from reading the code, not from a trace.

What it does.

- The page shows with its first three rows that have cards. With a banner and something to continue those are the banner, Continue Watching and Next Up.
- When a card first has focus and the rows are on the page, the other rows are added one at a time. There is a tenth of a second for the focus animation, then after each row a wait of 60 milliseconds, which the drawing of that row overlaps, and 40 milliseconds with the main thread free for a press.
- The page knows its rows are there, and how many, from the stack of rows itself, which reports its count upward. So the adding cannot start while the page still shows its spinner.
- While a title's page or the player covers the home page nothing is added. The adding carries on when the home page is back.
- If no card takes focus, for example because the viewer went up to the tabs while the rows loaded, the other rows are added four seconds after the rows arrive.
- Only the first draw is staged. A later rebuild that replaces rows builds them in one pass, as before.
- The limit is held in an object and not as a plain environment value, so each step redraws the stack of rows and not every view that reads the environment.
- Everywhere else, and on iPhone and iPad, there is no limit and the stack draws every row as upstream does.

**On the Apple TV.** Apple TV 4K (2nd generation), debug build of this branch, 2026-12-05. Nobody watched the TV. Presses were real remote presses from the XCUIRemote runner.

| What | All rows at once, `gratis/m5-home` | First three rows, this branch | Source |
| --- | --- | --- | --- |
| Rows handed to the page, to a banner card having focus | 3.16 and 3.52 seconds | 0.76 to 0.88 seconds on cold starts with no press. 0.86 and 0.80 after Select on the icon | The app's debug report |
| Select on the Gratis icon to a banner card having focus | About 5 to 6 seconds, two measurements added | 3.11 and 2.59 seconds | The press, the app's debug report |
| Rows handed to the page, to the first trailer frame | 6.6 seconds on the launch run, 7.2 and 9.2 on two cold starts | 4.8, 4.9 and 5.4 seconds | The trailer's event list |
| Every row on the page | With the first draw | 5.4 to 6.4 seconds after focus | The app's debug report |
| Memory after launch | 167 and 166 MB | 127 and 95 MB | tvOS's process report |

What the seconds after the page shows cost, on this branch.

- With no press, in the 8 seconds after the adding began the app missed 173 of 483 refreshes, 36%, with a longest gap of 0.599 seconds. Before, the same work was one stretch of about three seconds with nothing on screen and nothing in focus. Source: the app's frame counter.
- Down held for 6 seconds from the moment the adding began did not stop early. It ended on a card far down the page, at scroll 8809 of about 10000. In that hold the app missed 321 of 470 refreshes, 68%, with a longest gap of 0.769 seconds. Source: a real held press, the tvOS focus engine, the app's frame counter.
- Select at once, twice: the title's page opened with focus on Play. No row was added while it was up. After Back focus was on the banner card it left from and the last rows were in 1.2 seconds later. Source: real presses, the tvOS focus engine, the app's debug report.

So the page can be used about two and a half seconds sooner, and the first trailer starts about two seconds sooner. The price is about six seconds after that in which the app misses about a third of its refreshes while the other rows fill in below the screen. Whether that shows as stutter in the banner card's focus animation or the trailer's fade is not something a count can say.

The row pictures are asked for at card size on Apple TV, 380 points wide for a wide card and 260 for a tall one, where upstream asks for a fixed small size. That was the one attempt at the single press scrolling count and it did not change it: 55% of refreshes missed before and after. Memory after launch fell, as the table shows. See The second run under Checked on the real Apple TV on 2026-12-05.

**In the Simulator.** M4 Mac, debug builds, cold starts with no press. Source: the app's debug report.

| Build | From the banner being drawn to a card having focus | Every row drawn |
| --- | --- | --- |
| All rows at once, as on `gratis/m5-home` | About 1.3 seconds, one main thread stall of 1.2 to 1.3 seconds | With the page |
| Three rows first | 0.5 to 0.7 seconds, seven starts | 2.7 to 3.3 seconds after focus |
| Two rows first, debug launch flag | 0.4 seconds, two starts | 2.9 seconds after focus |
| One row first, debug launch flag | 0.3 seconds, two starts | 3.1 to 3.2 seconds after focus |

With real remote presses in the Simulator, on a build of this branch from before the last small changes: launch, start focus, the start trailer, the banner checks, Down and Up, the three heading checks, Down through all 19 rows one at a time, Back from the last row, six Rights and Lefts in a wide and a tall row, Down held to the last row and Up held back, Right held along a 57 card row, silence, the display mode, Back after a film to the card it was started from, and the shortest path to a film all passed. Three did not. A title's page was still loading 3.5 seconds after Select once, and passed on two more runs. An episode would not load in the player and a film was missing from Continue Watching, and both of those failed the same way on the unchanged `gratis/m5-home` build in the same hour, so they are not from this change. Why the episode would not load in the Simulator was not looked into.

Not checked.

- Two first rows, or one, on the Apple TV. `-GratisDebugHomeFirstRows` is there to measure it.
- A Release build. Debug builds make the app's own drawing slower, so every time above is likely longer than a viewer would get.
- The fallback page, when the plugin is off. It goes through the same stack of rows and was not run on this branch.

### The hold

The server picks some rows again on every request. So one fetched set is kept for 30 minutes and handed to every rebuild of the page in that time. Reading a row again does not ask the server.

When the set is older than 30 minutes, a new one is fetched and the server's rows are swapped as a set. That happens at three moments: when playback ends, when the app comes back to the foreground, and when the home page returns after more than a minute on another page. If the new fetch fails or brings nothing, the rows on screen stay and the fetch is tried again later, not sooner than a minute.

Cards carry the watch data that came with the fetch the first time they are drawn. Later reads of the same set leave watch data alone, so an old answer cannot undo what the app has learned since.

### The fallback

The stock home is drawn, full screen row included, when the plugin says it is off, when a request fails, or when the whole fetch takes more than 20 seconds. The banner is not drawn there. Its background is ink too, below the stock full screen picture, and its headings follow the same focus rule. The Recently Added and Recently Played settings apply there as before. The server is asked again the next time the page is built.

### How it is built

New files only, apart from one line in `MainTabView.swift`, the layout default in `SwiftfinDefaults.swift`, the heading hook and the row id in `PosterHStackLibrarySection.swift`, the card hook in `PosterButton.swift`, the row limit and the row count in `ContentGroupVStack.swift` and one string. The banner's view and the home tab are in the Apple TV target. The rest is shared.

| File | Job |
| --- | --- |
| `Shared/Gratis/Home/GratisHomeContentGroupProvider.swift` | The provider for the Home tab. Builds the rows, or hands over to the stock provider |
| `Shared/Gratis/Home/GratisHomeStore.swift` | Fetches the rows, holds one set, and asks for a rebuild when the set is too old. On iPhone and iPad it asks for the request rows too. Only `GET` is sent |
| `Shared/Gratis/Home/GratisHomeSectionLibrary.swift` | One server row as a library, so it draws as an ordinary `PosterGroup` |
| `Shared/Gratis/Home/GratisHomeModels.swift` | The section, the row and the fetched set |
| `Shared/Gratis/Home/GratisSpotlightStore.swift` | Reads the spotlight list and its titles once and keeps them while the app runs. Only `GET` is sent |
| `Swiftfin tvOS/Gratis/GratisBannerContentGroup.swift` | The banner row and its card. Tells the trailer player where focus is |
| `Shared/Gratis/Home/GratisBannerTitles.swift` | The banner's titles and their line of facts, used by both banners |
| `Shared/Gratis/Home/GratisBannerTrailer.swift` | The one trailer player, its rules and the layer that draws it in a card. Only `GET` is sent |
| `Swiftfin tvOS/Gratis/GratisHomeTab.swift` | The Home tab on Apple TV. Puts the page on ink and keeps focus off row headings until a card has focus. Headings stay on while a page opened from the home page covers it. Draws the first three rows with the page and adds the others once a card has focus |
| `Shared/Gratis/Home/GratisRowHeadingFocus.swift` | The environment value a row heading reads to know whether it can take focus, the one that tells a card which row it is in, the object that holds how many rows are drawn, and the preference that says how many rows the page has |
| `Swiftfin tvOS/Gratis/GratisHomeFocusReturn.swift` | Remembers the card focus left from and gives focus back to it after a film or a title's page and Back |
| `Shared/Gratis/Home/GratisHomeRowFocus.swift` | The value that marks the Apple TV home page, and `gratisFocusReturn`, the rule that sends focus coming back into a home row to the card it left |
| `Shared/Gratis/GratisCardShadow.swift` | A card's soft shadow on Apple TV, from a picture drawn once in place of a live shadow |
| `Shared/Gratis/Debug/GratisDebugHome.swift` | The home part of the debug report and the scroll commands |

One thing found on the way, read in the code and not tested. Upstream's stock home does not look as if it rebuilds itself when the account's libraries change. Its provider publishes those changes under a type the page does not listen to. The Gratis provider publishes them under the type the page does listen to.

### The home page on iPhone and iPad

Built on 2026-12-26 for build 3 of the iPhone and iPad app. Daylin compared the first builds with the TV apps and asked for the same home. The Android TV app is the model. Until then iPhone and iPad had upstream's home.

From the top of the page:

- The Gratis mark in the bar, where upstream has the word Home. The profile button stays on the right.
- The banner. One card for each title on the Gratis Spotlight list, moved with a swipe. The card that comes to rest gets the acid outline and, three seconds later, its trailer, with no sound. A tap opens the title. On iPhone the picture is on top and the text below it. On iPad the card is wide, as on a television. Trailers stop when the banner scrolls away, and none start in Low Data Mode, with Reduce Motion on or with video previews off.
- Continue Watching, with episode stills.
- Next Up, with the show's art, without episodes already in Continue Watching.
- My Media, the account's libraries as acid tiles.
- The server's rows in the server's order, all as posters.
- Request a Movie and Request a Show, where the server lists them. A tap opens a question with the title's poster and synopsis. Only the Request button in it sends anything, `POST /HomeScreen/DiscoverRequest`, and the server's answer shows in the same place. A title that was taken leaves the row.

Cards carry the marks of the TV app: an acid circle with the number of unwatched episodes, or a check, at the top right, a progress line, and under the picture the age rating and the critics' mark.

Pulling the page down fetches fresh rows. The hold and the fallback are the same as on Apple TV.

What differs from the TV on purpose:

- Nothing has focus on a touch screen, so the art of the focused title is not drawn behind the page.
- The tabs stay at the bottom of an iPhone and there is a Media tab, where the TV has Home and Search on top. On iPad the tabs are on top.
- The synopsis stays up while a trailer plays on iPhone, because it is not over the picture.
- iPhone pages stay upright, as in upstream. Only the player turns.

| File | Job |
| --- | --- |
| `Shared/Gratis/Home/GratisPhoneHomeTab.swift` | The Home tab, the ink and the mark in the bar |
| `Swiftfin/Gratis/Home/GratisPhoneBanner.swift` | The banner, its cards and when a trailer starts |
| `Swiftfin/Gratis/Home/GratisPhoneCards.swift` | Continue Watching and Next Up, and the label and marks of a card |
| `Swiftfin/Gratis/Home/GratisPhoneMyMedia.swift` | The library tiles |
| `Swiftfin/Gratis/Home/GratisPhoneRequestRow.swift` | The request rows and the question |
| `Shared/Gratis/Home/GratisTitleRequest.swift` | A title to ask for, and the one call that asks for it |

In debug builds `-GratisDebugRequestAnswer accepted` or `refused` answers the question without sending anything. Use it for every test. The server takes a request for a title it already has, so a real press always files a real request.

### Debug aids

Debug builds on tvOS only. None of them changes the server.

- The debug `status` command writes a `home` part. It holds the section list exactly as the server sent it, when it was fetched, each row the server sent with its card count, each row handed to the page in order with its title, shape and every card title, how many times the page was built, and where the page is scrolled to. Its `spotlight` part holds the ids in the order the server sent them, the titles drawn in order, and whether each has a logo and a synopsis. Its `trailer` part holds what the trailer is doing, the title focus rests on, the player's position, size and track counts, the seconds from focus to the first frame, which titles have a trailer, and a timed list of what happened. The trailer's address is never written, because it carries the account's token. Its `focus` part holds what kind of thing has focus, its frame on screen, whether it is inside the home page, and a timed list of headings being switched on and off as focus comes and goes, of when the banner was drawn, and of when the rows below the first three began to be added and when every row was drawn.
- `gratis.debug.homeTop`, `gratis.debug.homeDown` and `gratis.debug.homeUp` scroll the home page. `gratis.debug.homeRow0` to `gratis.debug.homeRow39` scroll it so that row is near the top. They set the scroll position. They do not move focus.
- `gratis.debug.homeBannerNext` and `gratis.debug.homeBannerPrev` move focus one card along the banner. Nothing can move focus off the banner from the Mac. tvOS only takes a focus request from where focus already is.
- `-GratisDebugHomePluginOff YES` behaves as if the plugin said it is off. Nothing is asked of the server.
- `-GratisDebugHomeSlow YES` behaves as if the server never answered. The app waits out its own 20 seconds and nothing is sent.
- `-GratisDebugHomeLate YES` holds the rows back for 8 seconds and then fetches them as usual. It is the slow start that still ends in the Gratis page.
- `-GratisDebugHomeShortHold YES` keeps a fetched set for one minute, not thirty.
- `-GratisDebugHomeSpotlightOff YES` behaves as if the server had no spotlight list. Nothing is asked of the server for the banner.
- `-GratisDebugHomeSpotlightSlow YES` behaves as if the spotlight list never arrived. The app waits out its own 12 seconds and nothing is sent for the banner.
- `-GratisDebugHomeSpotlightLate YES` holds the spotlight list back for 8 seconds and then reads it as usual, so it arrives after the rows.
- `-GratisDebugHomeNoAutoplay YES` behaves as if tvOS had video previews switched off.
- `-GratisDebugHomeNoTrailers YES` behaves as if no title had a trailer file. Nothing is asked of the server for trailers.
- `-GratisDebugHomeShortTrailer YES` ends a trailer after ten seconds, so its end can be watched.
- `-GratisDebugHomeFirstRows 2` draws that many rows with the page, not three. It is there to measure what each first row costs.

### Checked in the Simulator on 2026-12-03

**Simulator only in this part, and nobody held a remote.** Results are the app's own report and screenshots. The short run on the real Apple TV is under the next heading.

- The rows drawn were the sections received, less Continue Watching / Next Up and the empty My List, in the same order with the same titles. Card counts matched row by row, from 4 to 62 cards. The three Because You Watched rows were landscape and the rest portrait. A screenshot of every row was taken and three were looked at.
- In one launch the server listed the same genre twice. The repeat was dropped, so that launch had two genre rows.
- The whole fetch took 1.2 to 1.8 seconds.
- An episode was played to its end and into the next one, then Back. The server's rows, their cards and their fetch time did not change, and the page was not rebuilt.
- With the hold cut to a minute, 75 seconds of playback and Back swapped the server's rows as a set, with one rebuild. Continue Watching and Next Up kept the same cards.
- With the hold cut to a minute and focus on the first Continue Watching card, sending the app to the background and back swapped the server's rows. Focus was on the same card before and after.
- The plugin off switch gave the stock home with its full screen row. The slow switch showed the spinner, then gave the stock home after 20.07 seconds.
- Both schemes build.

The banner, the same day and the same way:

- The banner was the first row, with 15 cards for the 15 ids listed, in the listed order. The list and its titles took 0.29 to 0.34 seconds. All 15 titles had a logo and a synopsis.
- Three launches started on three different cards, as the server shuffles the list. Each was looked at: backdrop, logo, acid facts line, three lines of synopsis, the acid outline on the focused card and the next card at the right edge.
- With the banner on top the row check passed again. 19 rows were on the page and 19 were handed over, and every server row matched in order, title, shape and card count. Screenshots of all 19 rows were taken and the top two were looked at.
- With the hold cut to a minute and focus on the first banner card, sending the app to the background and back swapped the server's rows. The banner kept its cards and its order, and focus was on the same card before and after.
- The plugin off switch and the slow rows switch gave the stock home with no banner.
- The no spotlight list switch gave the page with no banner and all its rows, with focus on the first Continue Watching card.
- The slow spotlight list switch showed the spinner, then gave the page with no banner after 12.14 seconds.

The trailers, the same day and the same way. This part is the Simulator. The Apple TV runs are under the next heading.

- The trailer stream plays in the system player. Seven different titles' trailers played across the runs. The sizes read were 1920 by 1080 and 1440 by 1080.
- The wait ended 3.0 to 3.3 seconds after focus came to rest, and the first frame was drawn 3.2 to 4.5 seconds after focus.
- The player's item held one picture track and no sound track every time, and the player was muted.
- Screenshots showed the trailer filling the card, with the logo and the facts on top and the synopsis gone. Five were looked at.
- With the trailer cut to ten seconds it played to its end, the still and the synopsis came back, and it did not start again in the 16 seconds watched after that.
- Moving focus one card along with the debug command stopped the trailer and started the next card's three seconds, and that card's trailer played. Moving back did the same for the first card.
- A title with no trailer file on the server kept its still. So did every title with the no trailers switch.
- With the previews off switch no trailer started and no player was made.
- Sending the app to the background let the player go. Coming back started the three seconds again on the card that kept focus, and its trailer played from the start.
- With the hold cut to a minute, coming back also swapped the server's rows. The banner kept its cards, focus stayed on the same card and its trailer played again.
- A film opened by the debug launch played with no trailer player in existence. After Back, focus was on a banner card and its three seconds started.
- The display report showed no mode switch in progress and no requested mode while a trailer played. The Simulator cannot switch modes, so this only shows that nothing was asked for.
- The row check passed again with the trailer playing.

One trailer file has black bars at its sides inside the picture, so its card shows black at the right edge while it plays. That is the file, not the card. It is the trailer for It's a Wonderful Life, found in the pass below.

### Checked in the Simulator on 2026-12-03, the fourth pass

Simulator only, tvOS 27.2, Apple TV 4K (4th generation), tabs across the top. The Simulator takes no remote input, so focus was read from the app's own report and from screenshots. Nothing here has run on the real Apple TV.

- The background was read from full size screenshots. Empty parts of the page are exactly `#080A08`.
- Four launches were run on the final build: fast and slow, each with and without the banner. With the banner, focus was on the first banner card in both. With no banner, focus was on the first Continue Watching card in both. Before the heading rule, the slow start with no banner put focus on the Continue Watching heading, and a screenshot showed it.
- On a normal launch focus was on the first banner card about 0.3 seconds after the page showed. The trailer's first frame came 3.4 to 4.4 seconds after focus landed.
- A screenshot with headings unable to take focus was compared with one where they could. The heading pixels were the same.
- With the spotlight list held back 8 seconds, the page showed with no banner and stayed that way for a minute, with the list in hand and not drawn. Focus stayed on the first Continue Watching card. With the hold cut to a minute, sending the app to the background and back fetched new rows, the banner joined on top, focus went to its first card and its trailer started.
- With the spotlight list never arriving, the page showed at once with no banner, and the read gave up at 12 seconds.
- The plugin off switch and the slow rows switch gave the stock home, with ink below its full screen picture and focus on a card.
- All 15 banner cards were stepped through with the debug command. 14 played a trailer and one has no trailer file and kept its still. Three frames of each trailer were measured for a dark band at the card's right end. Only It's a Wonderful Life kept one, about 190 points wide on a 1647 point card, with a hard edge. Its film footage is a 4:3 picture inside a 16:9 frame. The studio logo at the start of the same file fills the width.
- A trailer cut to ten seconds played to its end and the still came back. Sending the app to the background let the player go, and coming back started the three seconds again.
- An episode was played by the debug launch, then Back. The row check passed after it: 19 rows on the page, 19 handed over, every server row matching. That launch opens the player before the home page has had focus, and after Back focus was on the Home tab, not on a card. Whether that happens after a film started from a card needs a remote.
- With the side menu chosen, on an earlier build of this pass, the menu held focus until 11 to 13 seconds after launch and focus then landed on the first banner card, or on the first Continue Watching card with no banner.
- The iPhone and iPad scheme built. It was not run.

### Checked on the real Apple TV on 2026-12-03

Two short runs, driven from the Mac. Nobody held a remote, nobody watched the screen and nobody listened. Results are the app's own report and screen captures. The main build was put back on the Apple TV straight after each run.

The first run, of the rows and the still banner:

- The page was the banner with 15 cards, Continue Watching, Next Up and 17 server rows. The row check passed: 19 rows on the page, 19 handed over, every server row matching in order, title, shape and card count.
- The rows took 0.97 to 1.26 seconds to fetch and the spotlight list 0.15 seconds.
- Captures of the top of the page and of four rows down to the last were taken. The top, a portrait row, a landscape row and the last row were looked at. They drew as in the Simulator.
- With the hold cut to a minute and focus on the first banner card, opening tvOS Settings and coming back swapped the server's rows, 17 rows for 16. The banner kept its cards, and focus was on the same card before and after.
- The plugin off switch gave the stock home with its full screen row and no banner.

The second run, of the trailers. No film was played, so no watch state changed.

- Three titles' trailers played inside their cards, at 1920 by 1080 and 1440 by 1080, each with one picture track and no sound track. Three captures of a trailer in its card were taken and two were looked at.
- The wait ended 3.0 to 3.1 seconds after focus came to rest and the first frame was drawn 3.3 to 3.5 seconds after focus.
- With the trailer cut to ten seconds it played to its end and the still came back.
- Moving focus along the banner with the debug command stopped a playing trailer and started the next card's three seconds.
- One title on the list had no trailer file. It kept its still and nothing was shown.
- Opening tvOS Settings let the player go. Coming back started the three seconds again and the trailer played from the start.
- The display report showed no mode switch in progress and no requested mode at every read, with mode matching switched on in tvOS.
- tvOS reported video previews on and Reduce Motion off. With the previews off switch no trailer started and no player was made.
- At launch the tab menu holds focus for several seconds before it closes. The first card's three seconds start when it closes, so the first trailer began 13 to 18 seconds after launch. The tab menu is upstream's and this branch does not change it.

Against Android TV, check 2 of the plan, from the first run's report. The order patch 0006 would draw from the same server answer is the banner, Continue Watching, Next Up, library tiles, then the server's rows in the server's order. With the library tiles left out, the Apple TV drew the same rows in the same positions with the same titles, and the banner held the same set of titles as the spotlight list. No Android TV was looked at.

### Checked in the Simulator on 2026-12-03 with real remote presses

The evening of the same day. Presses came from an XCUIRemote runner kept in the private device tools, so each one went through the tvOS focus engine the way a remote press does. Results are the focus engine's own item and frame, the app's report and screen captures. Nobody watched or listened, and the Apple TV was not used. Times and frame counts from the Simulator say nothing about the Apple TV.

- After a cold start from the Gratis icon with no other press, focus was on the first banner card and its trailer drew its first frame 4.7 seconds after focus.
- Right moved one banner card a press. A title with no trailer file kept its still. Select on a card whose trailer was playing opened the title's page, and Back put focus on the same card, where the trailer started again.
- Down from a playing trailer put focus on the first Continue Watching card and the trailer stopped.
- Up from a Continue Watching card lights that row's heading first. A second Up reaches the banner. So the banner is two presses above the first row, not one.
- Up from the banner goes to the tabs. Down from the tabs lands on a banner card.
- Up from a Next Up card reached the Next Up heading, and Select opened the row's own page. Back then put focus on a Continue Watching card. That is the fault described under Where focus starts. After the fix Back put focus on the Next Up heading.
- Down from the banner stopped once on each of the 19 rows, each time on one card that was fully on screen.
- Back from the last row scrolled to the top and put focus on the Home tab.
- Six Right and six Left presses in a wide row and in a tall row moved one card a press and ended on the first card.
- A held Down reached the last row. It can end on that row's heading, not on a card. A held Up came back to the banner.
- A film straight after a trailer, three times: Down from a moving trailer to a Continue Watching card and Select, twice, and Select on a banner card with its trailer moving and then on Play. Each film started, with 0.75 to 1.3 seconds from the player opening to the picture moving and no frames dropped in the first 5 seconds. A trailer played again on the banner after each. The Simulator decodes in software, so this is not the decoder check.
- A film started from Play on its own page goes back to that page on Back. A second Back gives the home page. Continue Watching has the played title first by then, and focus was on the first banner card twice and on the first Continue Watching card once.
- A title's page opened from a Continue Watching card started with focus on a genre chip, not on Play, three times in five. That page is upstream's and was not changed.
- The trailer player was muted, at volume 0 and had no sound track switched on in every read. A test tone app, built for this, played in the background from before Gratis opened through a cold start and two trailers. By its own log its sound never stalled and it was sent no interruption, pause or command. The Simulator does not interrupt one app's sound for another, so this shows the tool works and little more.
- The two tvOS switches were changed in tvOS Settings with real presses and put back. A Gratis opened after a change obeyed every time: stills with Auto-Play Video Previews off, a trailer with it on again, stills with Reduce Motion on. A Gratis that was left running did not, because the Simulator did not tell it. Its readings of both switches stayed as they were at launch and no change notice arrived. A second app that ran all through was told nothing either. Whether tvOS on the Apple TV tells a running app is for the run there.

### Checked on the real Apple TV on 2026-12-04 with real remote presses

The M5 run on the Apple TV, driven from the Mac. **Nobody watched the TV, listened to it or held the remote.** Every press was a real remote press from the XCUIRemote runner, through the tvOS focus engine, unless a row says debug launch flag. Each row names where its result came from. Check numbers are those of the M5 plan.

Two builds of this branch were used. The first had the two focus decisions of 2026-12-04, with the title page fix from `main` under it. The second added the trailer sound fix described below. Launch, the banner, the rows, scrolling and memory were measured on the first and not run again on the second. Silence, other sound and the film after a trailer were run on both. Check 9 was run on the second.

**M5 was not marked closed that day.** Check 12 was not run on the Apple TV, one step of check 10 was run with a different film, and M4 was still open. Both milestones were closed on 2026-12-05.

| Check | Result | What was measured | Source |
| --- | --- | --- | --- |
| 13, launch | Pass | Select on the Gratis icon to the rows and the banner being handed to the page: 2.03 and 1.64 seconds. tvOS started the process 0.15 and 0.13 seconds after the press | The press, tvOS's process start time, the app's report |
| Start focus | Pass | After a cold start with no other press, focus was on the first banner card | The tvOS focus engine, the app's report |
| Start trailer | Pass by the three second rule. See the note below | First frame 3.5 seconds after focus came to rest on the card. That was 6.6 seconds after the rows were handed to the page | The trailer's event list |
| 7, how a trailer looks | Pass by the numbers | A 1440 by 1080 picture cropped into a 1600 by 600 card. The app missed 0 of its own refreshes in 31.1 seconds of trailer. A capture shows the picture filling the card with the logo and the facts on top | The trailer player, the app's frame counter, one capture read |
| 7, the end | Pass | A 142 second trailer played to its own end. The still and the synopsis came back and it did not start again in the 15 seconds after | The trailer's event list, one capture read |
| 8, Right | Pass | One Right moved to the next card and the card left was a still. The new card's first frame came 5.9 seconds after focus came to rest | The press, the trailer's event list |
| 8, quick Rights | Pass | Six Rights in 3.6 seconds. Only the card focus stopped on went on to play | The press, the trailer's event list |
| 9, no trailer | Pass, with the debug launch flag | All fifteen banner titles have a trailer file now, so no card could show this by itself. With `-GratisDebugHomeNoTrailers YES`, two cards were held for 8 seconds each, the second reached with a real Right. Both kept the still with no picture and no error | Debug launch flag, the press, the trailer's event list, one capture read |
| 15, open and Back | Pass | Select on a card with its trailer playing opened the title's page with focus on Play. Back put focus on the same card and its trailer drew its first frame 3.3 seconds later | The press, the tvOS focus engine, one capture read |
| 8, Down and Up | Pass | Down put focus on a Continue Watching card and the trailer stopped 0.54 seconds after the press began. One Up put focus back on the banner card, which is the decision of 2026-12-04 | The press, the tvOS focus engine, the trailer's event list |
| Headings | Pass | Up from the banner went to the tabs and Down landed on a banner card. Up from a Next Up card lit the Next Up heading. Select on it opened the row's page and Back put focus on a card in Next Up | The press, the tvOS focus engine, one capture read |
| 15, the rows | Pass | Down from the banner stopped once on each of the 19 rows, each time on one card that was fully on screen. Six Rights and six Lefts in a wide row and in a tall row moved one card a press. Back from the last row scrolled to the top and put focus on the Home tab, with Gratis still running | The press, the tvOS focus engine, one capture read |
| 13, scrolling | Measured. No number was agreed | See Scrolling below | The app's frame counter |
| 13, memory | Pass | 163 MB after launch, 176 with a trailer playing, 209 at the last row, 217 at the end of a 56 card row. The same process ran from start to end. A second launch peaked at 198 MB | tvOS's process report |
| 15, silence | Pass | In 20 seconds of trailer the player was muted, at volume 0, with no sound track switched on in every read. tvOS's sound session did not change: 8 channels at 48000 Hz on the HDMI output. Gratis had nothing in Now Playing | The trailer player, tvOS's sound session |
| 15, other sound | Fail on the first build. Pass on the second | See The trailer and another app's sound below | The tone app's own log, tvOS's sound session |
| 11, display mode | Pass | While a trailer played tvOS reported no mode switch in progress and Gratis had asked for no mode | What tvOS reports |
| 10, a Dolby Vision episode after a trailer | Pass, three starts of three, one on the first build and two on the second | Down from a moving trailer, to the episode's card, Select, Select on Play, 16 to 18 seconds after leaving the trailer. Waits of 8.87, 8.24 and 8.56 seconds from the player opening to the picture moving, 6.0 to 6.4 of that the mode switch. 0 frames dropped in the first 5 seconds. Dolby Vision profile 8 accepted, hardware decode | The press, the player's trace, what tvOS reports |
| 10, Back | Pass | One Back closed the player onto the title's own page with focus on the Play shaped button. One more Back gave the home page with focus on the card the film was started from, which is the decision of 2026-12-04. Focus was still there six seconds later. A trailer played again on the banner, first frame 3.3 to 3.4 seconds after focus came to rest | The press, the tvOS focus engine, the app's report |
| 10, the second film | Run with another film | The list names the 46 Mbps Dolby Vision film. It was not in Continue Watching, so an HDR10 film was used. Wait 7.18 seconds, 0 dropped in the first 5 seconds, no stall. Two Backs returned to its card | The press, the player's trace, the app's report |
| 10, the shortest path | Pass, three of three, one on the first build and two on the second | Select on a banner card with its trailer moving, then Select on Play, which had focus with no extra move. Waits of 5.13, 4.23 and 4.17 seconds, 0 dropped in the first 5 seconds. Two Backs returned to the same banner card | The press, the player's trace, the tvOS focus engine |
| 12, the two tvOS switches | Not run | The run stopped before it. Neither switch was touched. See Not checked | |

**The start trailer.** The list written for a person counts from the page appearing and fails at more than 6 seconds. What was measured is 3.5 seconds from focus coming to rest, which is the three second rule and the time to the first frame. Focus came to rest 3.1 seconds after the rows were handed to the page, and that part was not looked into. When the page was first drawn was not measured. So against the list's count this start is near its limit and not settled.

**Scrolling.** The app counts the screen refreshes it missed. Presses from the runner load the Apple TV themselves, about 1.6 seconds of work a press, so the stock Movies grid was measured the same way as a baseline.

| What | Missed | Longest gap |
| --- | --- | --- |
| Home page, Down held to the last row, 15 seconds | 223 of 479 | 0.246 s |
| Home page, Up held back to the banner, 21 seconds | 203 of 524 | 0.217 s |
| Home page, Right held along a 56 card row, 39 seconds | 396 of 1632 | 0.381 s |
| Home page, ten single Downs | 585 of 1532, 38% | 0.250 s |
| Home page, Down held 6 seconds | 152 of 530, 29% | 0.139 s |
| Upstream Movies grid, ten single Downs | 269 of 1524, 18% | 0.395 s |
| Upstream Movies grid, Down held 6 seconds | 205 of 518, 40% | 0.338 s |
| Nothing pressed | 0 of 535 | none |

Held Down and Up on the home page missed 29% to 47% of refreshes, against 40% on upstream's own grid. Single presses missed about twice as many as on that grid. No gap was longer than 0.4 seconds and nothing froze. Whether that shows as stutter is not something a count can say. A held Down can end on the last row's heading and not on a card.

**The trailer and another app's sound.** A test tone app, kept in the private device tools, played in the background from before Gratis opened. On the first build tvOS sent it an interruption 11.95 seconds in, when the first trailer started, and its sound stopped. A player that starts makes the app's audio session active even when it is muted and plays no sound track, and with the default category tvOS then stops other apps' sound. The Simulator never does this, which is why it was not found there. The fix sets the session to mix with other apps before each trailer. On the second build the tone played 86.5 seconds of sound in 86.5 seconds of clock through a cold start and two trailers, with no interruption, pause or command, and tvOS told Gratis other sound was playing in 23 reads of 23. As a control, a film started in Gratis did interrupt the tone, so the tone app notices when its sound is taken. A film sets its own session, so film sound is unchanged.

**Found and left.**

- Every banner title has a trailer file now, so check 9 can only be run with the debug launch flag.
- The 46 Mbps Dolby Vision film did not appear in Continue Watching, also after it was played from ten minutes in. It does have a resume point. Those rows come from the server and the reason was not found.
- Captures were not taken during 2160p HDR playback, because of the memory shortage described under Device checks. So there is no capture of the films in check 10.
- After one section stopped early with the tvOS home screen in front, about thirty Up presses and one Right meant for Gratis went to the tvOS home screen. No Select was sent and nothing was opened or changed. The scripts now check that Gratis is in front before every section.

**What no tool here can know.** Whether the TV was on. Its Dolby Vision badge or picture mode. What the receiver's display showed. Whether a trailer's fade, crop and motion look right, whether scrolling looks smooth, and whether a trailer is silent to the ear. The numbers above are what the Apple TV drew, sent and counted.

### Checked on the real Apple TV on 2026-12-05

Two runs, both driven from the Mac. **Nobody watched the TV, listened to it or held the remote.** Every press was a real remote press from the XCUIRemote runner, through the tvOS focus engine, unless a row says debug launch flag. Each row names where its result came from.

**M5 is closed.** Daylin set the rule that morning: M5 closes if check 12 passes and the repeat of launch, the banner, the rows, scrolling and memory passes. Both did, on the build that was merged. See The second run.

**The first run**, from about 9:40 to 11:05, on the same build as the second one of 2026-12-04, the one with the trailer sound fix. Check 12 passed. The repeat of launch, the banner and the rows passed. Held scrolling to the last row and back, the long row and memory were not finished, and the single press scrolling run had one gap over 0.4 seconds. The Apple TV was short of memory through this run. See Found today.

| Check | Result | What was measured | Source |
| --- | --- | --- | --- |
| 12, video previews off | Pass | Auto-Play Video Previews was switched off in tvOS Settings with Gratis left running. Two banner cards that then took focus stayed stills for 8 seconds each, with no trailer frame. The running app logged that tvOS said previews were off | Real presses in tvOS Settings, the Settings accessibility tree, what tvOS tells Gratis, the trailer's event list, one capture read |
| 12, on again | Pass | With the switch on again and Gratis still running, the app logged that previews were on and a trailer played | Real presses, the trailer's event list |
| 12, Reduce Motion | Pass | With Reduce Motion on and Gratis left running, a banner card that took focus stayed a still for 8 seconds. tvOS told Gratis reduce motion was on | Real presses, the Settings accessibility tree, the trailer's event list, one capture read |
| 12, put back | Pass | Both switches were read before the check: Reduce Motion Off, Auto-Play Video Previews On. Both were read again after it and were the same. A Gratis opened fresh then played a trailer | The Settings accessibility tree, the trailer's event list |
| 13, launch | Pass | Select on the Gratis icon to the rows and the banner being handed to the page: 2.04 and 2.34 seconds. tvOS started the process 0.12 and 0.10 seconds after the press. Memory 167 and 166 MB | The press, tvOS's process start time, the app's report |
| Start focus | Pass | After a cold start with no other press, focus was on the first banner card | The tvOS focus engine, the app's report |
| Start trailer | Pass by the three second rule | First frame 3.6 seconds after focus came to rest on the card, 6.6 seconds after the rows were handed to the page | The trailer's event list |
| 7, how a trailer looks | Pass on the second run | The app missed 0 of its own refreshes in 162.2 seconds of a 1920 by 1080 trailer. The first run's result is a tool failure: two captures took about 40 seconds each, so the trailer had ended before the second read | The trailer player, the app's frame counter |
| 7, the end | Pass | A trailer played to its own end, the still came back and it did not start again in the next 15 seconds | The trailer's event list |
| 8, Right and quick Rights | Pass, twice | First frame 3.3 and 3.4 seconds after focus came to rest on the next card. Six Rights in 2.8 seconds, and only the card focus stopped on went on to play | The press, the trailer's event list |
| 15, open and Back | Pass once of two | Second run: Select on a card with its trailer playing opened the title's page with focus on Play, and Back put focus on the same card with a first frame 3.4 seconds later. First run: 3.5 seconds after Select the title's page was still loading, nothing had focus and the trailer was still playing under it. Back returned to the card. See Found today | The press, the tvOS focus engine |
| 8, Down and Up | Pass, three times | The trailer stopped 0.61, 0.61 and 0.69 seconds after the Down press began. One Up put focus back on the banner card and its first frame came 3.3 to 3.4 seconds later | The press, the tvOS focus engine, the trailer's event list |
| Headings | Pass, three times | Up from the banner went to the tabs and Down landed on a banner card. Up from a Next Up card lit the Next Up heading. Select on it opened the row's page and Back put focus on a card in Next Up | The press, the tvOS focus engine |
| 15, the rows | Pass, twice | Down from the banner stopped once on each of the 19 rows, and on a later run on each of 18, each time on one card fully on screen. A third run stopped at the fourth row when tvOS ended the press runner, which is a tool failure. Back from the last row scrolled to the top with Gratis still running, twice. Six Rights and six Lefts in a wide row and in a tall row moved one card a press, once | The press, the tvOS focus engine |
| 13, held scrolling to the last row and back | Not finished | The one run that reached it timed the hold at 77 seconds and counted more missed refreshes than refreshes, so its numbers are not used. Memory read 200 MB at the last row | |
| 13, the long row and memory | Not run | The press runner was ended before them three times | |

**Scrolling in the first run.** Measured the same way as on 2026-12-04, with captures switched off, at 10:53 while the Apple TV was short of memory.

| What | Missed | Longest gap |
| --- | --- | --- |
| Home page, ten single Downs | 662 of 1195, 55% | 0.559 s |
| Home page, Down held 6 seconds | 166 of 461, 36% | 0.161 s |
| Upstream Movies grid, ten single Downs | 266 of 1215, 22% | 0.366 s |
| Upstream Movies grid, Down held 6 seconds | 254 of 435, 58% | 0.595 s |
| Nothing pressed | 0 of 509 | none |

The rule set on 2026-12-05 is that scrolling passes if held scrolling is no worse than upstream's Movies grid measured the same way and no single gap is over 0.4 seconds. Held scrolling met it: 36% against 58%, longest gap 0.161 seconds. The single press run did not: one gap of 0.559 seconds. On 2026-12-04 the same run had no gap over 0.25 seconds.

**The second run**, from 12:37 to 12:59, on a debug build of `gratis/m5-home-speed`: the first run's build plus the first draw change and the card size pictures. This is the code that was merged. Captures were switched off, apart from the ones a check reads. tvOS did not end the press runner once.

| Check | Result | What was measured | Source |
| --- | --- | --- | --- |
| 13, launch | Pass | Select on the Gratis icon to the rows and the banner being handed to the page: 2.25 and 1.79 seconds. The banner began to draw at 2.51 and 2.09 seconds and a banner card had focus at 3.11 and 2.59 seconds, which is when the page can be used. tvOS started the process 0.12 and 0.08 seconds after the press. Memory 127 and 95 MB | The press, tvOS's process start time, the app's report |
| Start focus | Pass | After a cold start with no other press, focus was on the first banner card | The tvOS focus engine, the app's report |
| Start trailer | Pass | First frame 4.0 seconds after focus came to rest on the card, 4.8 seconds after the rows were handed to the page | The trailer's event list |
| 7, how a trailer looks | Pass by the numbers | A 1920 by 1080 picture in a 1600 by 600 card. The app missed 0 of its own refreshes in 6.2 seconds of trailer | The trailer player, the app's frame counter, one capture read |
| 8, Right and quick Rights | Pass | One Right moved to the next card, first frame 3.3 seconds after focus came to rest. Six Rights in 2.8 seconds, and only the card focus stopped on went on to play | The press, the trailer's event list |
| 9, no trailer | Pass, with the debug launch flag | Every banner title has a trailer file. With `-GratisDebugHomeNoTrailers YES`, two cards were held for 8 seconds each, the second reached with a real Right. Both kept the still with no picture and no error | Debug launch flag, the press, the trailer's event list |
| 15, open and Back | Pass | Select on a card with its trailer playing opened the title's page with focus on Play and the trailer stopped. Back put focus on the same card, first frame 3.3 seconds later | The press, the tvOS focus engine, the trailer's event list |
| 8, Down and Up | Pass | The trailer stopped 0.62 seconds after the Down press began. One Up put focus back on the banner card, first frame 3.2 seconds later | The press, the tvOS focus engine, the trailer's event list |
| Headings | Pass | Up from the banner went to the tabs and Down landed on a banner card. Up from a Next Up card lit the Next Up heading. Select on it opened the row's page and Back put focus on a card in Next Up | The press, the tvOS focus engine |
| 15, the rows | Pass | Down from the banner stopped once on each of the 19 rows, each time on one card fully on screen. Back from the last row scrolled to the top with Gratis still running. Six Rights and six Lefts in a 16 card wide row and a 19 card tall row moved one card a press | The press, the tvOS focus engine |
| 13, held scrolling to the last row and back | Pass | Down held 10 seconds reached the last row and ended on its heading. Up held 10 seconds reached the banner. The app missed 243 refreshes against 197 drawn going down, longest gap 0.272 seconds, and 261 against 181 coming back, longest gap 0.234 seconds | The press, the app's frame counter |
| 13, the long row | Pass | Right held 25 seconds along a 57 card row to its end. The app missed 463 of 861 refreshes, longest gap 0.347 seconds | The press, the app's frame counter |
| 13, memory | Pass | MB: 127 and 95 after launch, 155 with a trailer playing, 212 at the last row, 215 after the holds, 222 at the end of the long row, 221 at the end. Peak since launch 295. The same process ran from start to end and the home page was built once. tvOS thermal state nominal | tvOS's process report |
| 15, silence | Pass | In 20 seconds of trailer the player was muted, at volume 0, with no sound track switched on in every read. tvOS's sound session did not change: 2 channels at 48000 Hz on the HDMI output. Gratis had nothing in Now Playing | The trailer player, tvOS's sound session |
| 11, display mode | Pass | While a trailer played tvOS reported no mode switch in progress and Gratis had asked for no mode | What tvOS reports |
| 15, other sound | Pass | The tone app played 70.8 seconds of sound in 70.8 seconds of clock from before Gratis opened through two trailers, with no interruption logged. As a control a film was then started in Gratis, and the tone app logged the interruption 4.25 seconds later | The tone app's own log, tvOS's sound session, the player's report |
| 10, a Dolby Vision episode after a trailer | Pass | Down from a moving trailer to the episode's card, Select, Select on Play, 13.6 seconds after leaving the trailer. 9.9 seconds from the player opening to the picture moving, 6.1 of that the mode switch. 0 frames dropped in the first 5 seconds. Dolby Vision profile 8 accepted, hardware decode | The press, the player's trace, what tvOS reports |
| 10, Back | Pass | One Back closed the player onto the title's own page with focus on Play. One more Back gave the home page with focus on the card the film was started from, still there six seconds later. A trailer then played on the banner, first frame 3.5 seconds after focus came to rest | The press, the tvOS focus engine, the app's report |
| 10, the second film | Not run | The film the list names was not in Continue Watching, as on 2026-12-04, so there was no card to start it from. This is the one result of the run that is not a pass. See Not checked | The app's report |
| 10, the shortest path | Pass | Select on a banner card with its trailer moving, then Select on Play, which had focus with no extra move. A wait of 4.54 seconds, 0 dropped in the first 5 seconds. Two Backs returned to the same banner card | The press, the player's trace, the tvOS focus engine |
| 12, video previews off | Pass | Auto-Play Video Previews was switched off in tvOS Settings with Gratis left running. Two banner cards that then took focus stayed stills for 8 seconds each. The running app logged that tvOS said previews were off | Real presses in tvOS Settings, the Settings accessibility tree, what tvOS tells Gratis, the trailer's event list |
| 12, on again | Pass | With the switch on again and Gratis still running, the app logged that previews were on and a trailer played | Real presses, the trailer's event list |
| 12, Reduce Motion | Pass | With Reduce Motion on and Gratis left running, a banner card that took focus stayed a still for 8 seconds. tvOS told Gratis reduce motion was on | Real presses, the Settings accessibility tree, the trailer's event list |
| 12, put back | Pass | Both switches were read before the check: Reduce Motion Off, Auto-Play Video Previews On. Both were read again after it and were the same. A Gratis opened fresh then played a trailer | The Settings accessibility tree, the trailer's event list |

**Scrolling in the second run.**

| What | Missed | Longest gap |
| --- | --- | --- |
| Home page, ten single Downs | 661 of 1205, 55% | 0.292 s |
| Home page, Down held 6 seconds | 177 of 442, 40% | 0.149 s |
| Upstream Movies grid, ten single Downs | 205 of 1222, 17% | 0.349 s |
| Upstream Movies grid, Down held 6 seconds | 244 of 452, 54% | 0.421 s |
| Nothing pressed | 0 of 522 | none |

By the rule of 2026-12-05 scrolling passes: held scrolling missed 40% against 54% on upstream's grid, and no gap on the home page was over 0.4 seconds in any part of this run. Single presses still miss about three times as many refreshes as on upstream's grid. One attempt was made to bring that down, by asking for row pictures at card size, and it did not. Daylin said not to hold M5 for it. Why single presses cost more here than held ones was not found. Each press from the runner is about 1.6 seconds of work on the Apple TV by itself, so these counts are higher than a hand on a remote would give, on both pages.

The Dolby Vision episode's wait of 9.9 seconds is longer than the 8.2 to 8.9 seconds of 2026-12-04. It is one start, and the mode switch part is the same.

**The third run**, from 13:07 to 13:25, after M5 was closed. A debug build of the branch `gratis/release-ready`, which is the merged code plus changes that should not touch the home page: the app's name in the other languages, the colour of the chapter time, the logger's label and the version number. The run was repeated because that build was going onto `main`. Check 12 was not run again, so no tvOS setting was touched. Real presses, captures off.

39 results. 37 passed or were measurements. Two did not pass, and neither is new behaviour of the app.

- Held Up from the last row. The page had 18 rows this time, the hold reached the banner before its six seconds were up and went on to the tabs, which is where Up from the banner goes. The script counts only the banner as arriving. Longest gap in that hold 0.260 seconds.
- The second film of check 10, which is not in Continue Watching.

The numbers, with their sources as in the second run.

- Launch: a banner card had focus 3.28 and 2.59 seconds after Select on the icon. First trailer frame 4.0 seconds after focus came to rest, 4.7 after the rows were handed over.
- Down held 11 seconds to the last row: longest gap 0.246 seconds.
- **Right held 25 seconds along the 57 card row: 422 of 903 refreshes missed, longest gap 0.578 seconds.** That is over the 0.4 seconds of the rule. In the second run the same hold had 0.347. So the rule is met in some runs and not in others, and the long row is where it breaks. This is recorded here and not acted on. M5 was closed on the second run.
- Ten single Downs on the home page 629 of 1222, 51%, longest gap 0.279 seconds. Down held 6 seconds 193 of 462, 42%, longest gap 0.141. Upstream's Movies grid 198 of 1359, 15%, and 228 of 460, 50%, longest gaps 0.328 and 0.377.
- Memory, MB: 129 and 116 after launch, 149 with a trailer, 195 at the last row, 199 at the end. Peak 281.
- A Dolby Vision episode after a trailer waited 8.06 seconds, 5.5 of it the mode switch, 0 frames dropped in the first 5 seconds. Back returned to its card. The shortest path waited 5.92 seconds.
- Silence, the display mode, another app's sound with its control, the rows, the headings, the banner checks and check 9 with the debug flag passed as before. tvOS's sound session read 6 channels on the HDMI output this time and 2 in the second run. It did not change while a trailer played in either.

**When the page is up.** Measured between the two runs, on the build that draws every row at once. The rows being handed to the page is not the page being on screen. On two cold starts with no press, the banner began to draw 0.36 and 0.42 seconds after the rows were handed over, and a banner card first had focus at 3.16 and 3.52 seconds. Nothing responds before that. So from Select on the Gratis icon to a page that can be used is about 5 to 6 seconds, adding the two measurements. The first trailer frame came 3.6 to 6.0 seconds after focus. These two starts were on a build that also asked for smaller row pictures, 360 and 250 points wide, which was never committed to `gratis/m5-home`. A later version at 380 and 260 points is on `gratis/m5-home-speed`. See The first draw. Source: the app's debug report. Reading the code, the page builds every row in one pass on the main thread, and tvOS cannot move focus off the loading spinner until that pass ends. The first draw change is the one attempt Daylin asked for at this, and the second run has it.

**Found today.**

- In the first run tvOS ended the press runner three times, at 10:10, 10:29 and 10:42, and about half the captures failed. tvOS's own memory reports show it ending `testmanagerd` and the screen capture daemon for passing their memory limits while the system was short of memory. In those reports the display server held 539 to 1088 MB, the media playback daemon 194 to 289 MB and Gratis 177 to 243 MB, with 33 to 150 MB free. The Apple TV was restarted from the Mac at 10:17 and that did not cure it. No setting was changed. Whether the home page's row pictures are what fills the display server was not measured. In the second run, with captures off and the row pictures at card size, it did not happen. Which of the two made the difference was not separated.
- A title's page that takes more than about 3.5 seconds to load shows its loading spinner with nothing in focus, and a trailer that was playing on the banner keeps playing under it until the page takes focus. Seen once on the Apple TV and once in the Simulator.

**The screensaver.** Run in the afternoon on a debug build of the code on `main`. Gratis was started from its icon with a real Select, and focus rested on the first banner card. No press was sent for 16 minutes. One capture and one read of the app's own report were taken each minute.

- The trailer played and finished inside the second minute. While it played, its player reported that it does not hold the display awake.
- The captures at minutes 2 to 14 show the home page with the card's still picture. The capture at 14 minutes 6 seconds after the last press shows the home page. The capture at 15 minutes 5 seconds shows the tvOS aerial screensaver, and so does the one at minute 16.
- With the screensaver up, Gratis still answered, and reported that no banner card was selected and no trailer was playing.
- One real Menu press ended the screensaver. A capture seven seconds later shows the home page with the same card outlined and its still picture.
- Earlier the same afternoon, with no press for five minutes on the Settings tab, the captures at minutes 1 and 5 show the Settings tab.

So the screensaver starts over the home page, between 14 and 15 minutes after the last press on this Apple TV. tvOS's own screensaver setting was not read or changed. A trailer is far shorter than that wait, so the screensaver starting while a trailer is still playing did not come up and was not forced.

**How the Apple TV was left.** At 2:17 pm: the tone app and the press runner uninstalled, a debug build of `main` installed and started from its icon with a real Select, a banner card in focus, the trailer finished and nothing playing, by the app's own report and one capture. Reduce Motion and Auto-Play Video Previews were read from tvOS Settings at 2:14 pm with real presses and were Off and On, as found. tvOS Settings was left on its first page. Later the same day the TestFlight build replaced this build, see M6, the first upload.

**What no tool here can know.** Whether the TV was on. Whether a card that stayed a still looked right, whether a trailer's motion and scrolling look smooth, and whether anything was heard. The numbers above are what the Apple TV drew, reported and counted.

### Not checked

- The 46 Mbps Dolby Vision film started straight after a trailer. It could not be reached from the home page on 2026-12-04 or on 2026-12-05, because it is not in Continue Watching.
- The checks above on a Release build. Every measured run used a debug build. A Release build was started and played on the Apple TV on 2026-12-05, see Release readiness.
- How a trailer looks to a person on the television: the fade, the crop and whether motion is smooth.
- That a trailer is silent to the ear. Nobody listened.
- The screensaver starting while a trailer is still playing. It starts over the home page after about 15 minutes, and a trailer ends long before that.
- Thirty minutes on the home page, then a film and Back.
- A trailer that fails part way.
- What happens to focus when it sits on a server row that is swapped away.
- A spotlight title with no logo and one with no backdrop. Every title on the list today had both.
- The banner joining late while focus is far down the page. The banner then appears above what is on screen, and what that does to the rows in view was not seen.
- An Apple TV on which the side menu was chosen by hand. It keeps the side menu and the ten second wait.
- That Continue Watching and Next Up change after watching. That is upstream's own behaviour and those two rows use upstream's libraries, but it was not shown in this run because the episode played was finished, not left part way.
- The Recently Added and Recently Played switches in the fallback. The stock provider is called as it is, so they should apply. They were not toggled.
- A real plugin that is off and a real slow server. Only the debug switches were used, because the server is never changed for a test.

## M4 checks

**M4 was closed on 2026-12-05.** The record of how is below.

M4 is done when checks 1 to 7 in the list under Needs a person pass on the real Apple TV. Since the rule change of 2026-12-03 Claude runs them, with real presses. See Who runs them under Device checks. Check 8 is the one owed from M2. It is run with the rest and does not hold M4 up.

On 2026-12-03 every item that can be driven from the Mac was run on the Apple TV. **None of it was checked by a person.** The results are the player's report, tvOS's report and screen captures, and the presses were the debug remote, which does not go through the focus engine. Details are in the Apple TV run on 2026-12-03.

On 2026-12-04 all eight were run on the Apple TV with real presses. **None of it was seen or heard by a person.** Details are in the Apple TV run on 2026-12-04.

| Check | Result on 2026-12-04 | Source |
| --- | --- | --- |
| 1 | Pass | Real presses, the player's report, the tvOS focus engine |
| 2 | Pass | What tvOS reports, and the player's report |
| 3 | Pass, with the fix of pull request 15 | What tvOS reports, and the player's report |
| 4 | Pass. One finding left open, the 2160p SDR film stays at 60 Hz | The player's report, what tvOS reports, nine captures |
| 5 | Pass. Dolby Vision is within what Daylin accepted on 2026-12-03. SDR holds about 3 seconds on the first frame, which Daylin accepted on 2026-12-05 | The player's trace, what tvOS reports |
| 6 | Accepted for now by Daylin on 2026-12-05 and logged under Known issues. Started with a real Select on Play, 66 to 227 frames dropped in the first 3 seconds of moving picture, six starts of six. Started with the debug launch flag, 0 to 19. Clean after ten seconds either way. Cause not found | The player's report |
| 7 | Pass | Real presses, the player's report |
| 8 | Pass | Real presses, the tvOS home screen's focus, a capture |

**M4 is closed.** On 2026-12-04 checks 5 and 6 were measured and left for Daylin. On 2026-12-05 Daylin decided both.

- Check 5. An SDR start wait of about 3 seconds is accepted. It is the switch from 60 Hz to 24 Hz, and turning frame rate matching off is not an option.
- Check 6. The dropped frames in the first seconds of the 46 Mbps film are accepted for now. They are logged under Known issues in Playback notes, with the difference between a real press and the launch flag, so they can be looked at later.
- The 2160p SDR film that stays at 60 Hz is logged there too.

Nothing in M4 was seen or heard by a person. What no tool here can know is listed at the end of the Apple TV run on 2026-12-04.

### Run from the Mac, not seen by a person

| Check | Result |
| --- | --- |
| All twenty samples start and keep playing | Pass, twice. A screen capture of each shows a picture |
| The player and tvOS report Dolby Vision | Pass. The player reports Dolby Vision accepted and tvOS reports a switch to Dolby Vision at 23.98 Hz |
| Skip Intro appears, Select skips, the button leaves after 8 seconds | Pass with the debug remote |
| Each of Select, Up, Down, Left, Right, Play/Pause and a touch brings the button back | Pass with the debug remote |
| Back does not trap the viewer while the button is up | Pass with the debug remote |
| Credits skip and the next episode starts with English subtitles | Pass |
| The episode with two credits segments plays the scene between them | Pass |
| A film's credits play and offer Skip Credits. Select ends the film | Pass with the debug remote |
| The last episode of a series plays its credits and offers Skip Credits | Pass |
| A subtitle track changed or turned off does not carry over to the next episode | Pass |
| Skip Intro then Left does not freeze | Pass, three of three. The build without the fix froze in two of three |
| Jumps back in a 2160p film resume | Pass. Under a second at 12 Mbps and up to 2.8 seconds at 46 Mbps |
| The Dolby Vision episode starts | Pass, 17 of 17. Each start holds on the first frame for about 6 seconds during the mode switch |
| Dropped frames on the 46 Mbps Dolby Vision film | 21 to 43 in the first 3 seconds of a start, then none for four minutes |
| With the controls hidden, one Play/Pause press pauses and brings the controls up | Pass with the debug remote, two of two |
| Paused with the controls hidden, one Play/Pause press resumes | Pass with the debug remote |
| A pause in the intro keeps Skip Intro up with focus above the controls, past its 8 seconds | Pass with the debug remote, three of three |
| Select on it during the pause skips the intro and plays on | Pass with the debug remote, three of three |
| A pause just after a Left jump, with only the progress bar up, does the same | Pass with the debug remote |
| After Back during the pause, Skip Intro stays with focus and Select skips and plays on | Pass with the debug remote |
| Play/Pause during the pause resumes without skipping, and the button returns when the controls leave | Pass with the debug remote |
| A pause in a film's credits keeps Skip Credits up with focus | Pass with the debug remote |

### Needs a person

These were written for a person with the remote in hand, eyes on the TV and the receiver's display. Since 2026-12-03 they are run from the Mac, like this.

| Check | How it is decided now |
| --- | --- |
| 1, 7 | Real presses through the focus engine, the player's report and screen captures |
| 2 | What tvOS reports it is sending to the display |
| 3 | What tvOS and the player report is sent as sound |
| 4 | Measured for each format: start wait, dropped frames and sync, with a screen capture |
| 5 | Measured. About 3 seconds for SDR and about 6 for Dolby Vision is acceptable, by Daylin's decisions of 2026-12-03 and 2026-12-05 |
| 6 | Measured. Frames dropped, and when, against the moment the picture starts to move |
| 8 | Real presses on the tvOS home screen and a screen capture of the top of the screen |

The list as it was written:

1. With the real remote, Skip Intro takes focus when it appears and Select on it skips. After it has left, a press on the clickpad brings it back. Left, Right and Back behave sensibly while it is up. A pause while it is up keeps it on screen above the controls with focus, Select then skips and resumes, and Down and Up move between it and the controls. Daylin decided on 2026-12-03 that a pause keeps the button, so this now checks the new behaviour. The debug remote reads focus from the app. It cannot press through the focus engine.
2. The TV shows Dolby Vision on a Dolby Vision title, by its badge or its picture mode. tvOS says it switched. Nobody has seen the TV do it.
3. The receiver shows Atmos on an E-AC-3 Atmos title, and a TrueHD title gives 7.1 sound.
4. One title for each row of the Apple TV table looks and sounds right. The screen captures show a normal picture from the Apple TV. They cannot show what the TV made of it, and nothing has been heard.
5. The start of an item. Each start holds on the first frame while the TV changes mode, about 1.5 seconds for SDR and about 6 for Dolby Vision. Say whether that looks acceptable or needs work.
6. The start of the 46 Mbps Dolby Vision film. Say whether the dropped frames in the first 3 seconds show as stutter.
7. With the controls hidden, one Play/Pause press on the real remote pauses the picture and brings the controls up, and a second press resumes. Daylin decided on 2026-12-03 that Gratis pauses on the first press, so this now checks the new behaviour.
8. The Top Shelf image shows when Gratis is focused in the top row of the tvOS home screen. This one is M2.

## Banner and library tiles

Part 4 of the brief of 2026-12-06, on branch `gratis/banner-and-tiles`. Checked in the Simulator on 2026-12-06 with real remote presses. Nothing here has run on the Apple TV yet.

### The banner card rests in one place

The report: the banner cards were out of line after Left and Right.

| When | Left edge of the card with focus, points |
| --- | --- |
| Before, at the start | 36 |
| Before, after each Right | 216 |
| Before, after each Left | 56 |
| After, at the start and after every press | 36 |

- The cause. The banner was a plain horizontal scroll view. tvOS scrolled just far enough to bring the card with focus on screen, so where the card stopped depended on which way the press went.
- The fix. The row uses view aligned scrolling. Each card is a scroll target, the leading margin is the page's 60 points, and there is room after the last card so that it reaches the margin too. It is in `GratisBannerContentGroup.swift`, a Gratis file.
- 36 is the 60 point margin less the 24 points the card grows to each side with focus. It is 1600 points wide and 1648 with focus.
- Measured from the accessibility frame of the card with focus: 14 Rights then 14 Lefts across all 15 cards, left edge 36 after every press, spread 0 points. Before the change the spread was 180 points over 5 Rights and 5 Lefts.
- From captures: the card before shows as a strip of about 20 points at the left edge and the card after as a strip of about 220 points at the right edge. It is the same after the first Right, on the last card (which has no card after it) and back on the first card.
- The banner's other behaviours, each with real presses: focus starts on the first card and its trailer starts. A Right starts the next card's trailer. Down goes to the first row and Up comes back to the same card in the same place. Select opens the title and Back comes back to the same card in the same place. A held Left ends on the first card and a held Right moves along the row, both resting at 36.
- Not checked: that each press is one smooth slide. A capture is a still. Where the card rests is right, and the motion between is for the Apple TV with a hitch recording.

### The library tiles of the Media tab

The report: the Genres tile was stretched.

- The cause. With the random image setting on, a tile took three random items of its library and the first picture any of them had. Genres is a library of sets, and its sets have portrait posters and no backdrops. The tile is landscape and drew the picture at the tile's shape, whatever the picture's own shape, so the poster was pulled wide. A capture from before the change shows the Comedy set's poster across the Genres tile.
- The fix is in the new `Shared/Gratis/Library/GratisLibraryTile.swift`, with a hook in upstream's `UserViewLibrary.swift`.
  1. The random query asks the server only for items that have a backdrop, with `imageTypes` set to Backdrop, and the tile shows that backdrop. On Apple TV it is asked for at 430 points wide times the screen's scale, which is the width of a tile with focus. Upstream asked for 200.
  2. In a library of sets where no set has a backdrop, three random sets are asked for. Each in turn is asked for one random film that has a backdrop, until one is found.
  3. If that finds nothing, the tile shows the library's own art with no title over it, because that art carries the library's name.
  4. Whatever the picture is, it fills the tile at its own shape and is cropped. It is never stretched. The list style draws it the same way.
- The random image setting is left as it was. Off still shows the library's own art.
- The Favorites tile has no art of its own. With no favourite that has a backdrop it is a plain tile with its name, as it was before.
- Debug builds list what each tile picked in the status, under `home.libraryTiles`: the library, how the picture was found, the item, the image type and the picture's size in pixels.

Checked in the Simulator on a debug build, with real presses to the Media tab. The picks come from the app's own list, the look from captures.

| Tile | Ten opens | Picture |
| --- | --- | --- |
| Movies | 10 random films | Backdrop, 860 by 484 pixels, 1.78 |
| Shows | 10 random shows | Backdrop, 860 by 484, 1.78 (one at 860 by 483) |
| Collections | 10 random sets that have a backdrop | Backdrop, 860 by 484, 1.78 |
| Genres | 10 films, each from a random set | Backdrop, 860 by 484, 1.78 |
| Favorites | No pick, 10 times | Plain tile with its name |

- 40 pictures over ten opens, every one a backdrop at 1.78, so none was a poster. The Genres tile took the second path every time. Captures of opens 1, 5 and 10 show every picture at its own shape.
- 860 pixels is 430 points at the Simulator's scale of 2.
- List style, set in Settings, Customize, Libraries with real presses and put back to Grid after: the small pictures are landscape and cropped, not stretched.
- Random image off, set with real presses and put back on after: each library shows its own art, 960 by 540 pixels, with no title over it.
- Before the change, one capture: the Genres tile showed a portrait poster pulled to the tile's shape.

Not checked:

- Anything on the Apple TV, where the screen's scale and so the picture's pixel size may differ.
- The third path. Every library on the server has items with backdrops, so no tile fell back to the library's own art while Random image was on.
- A live TV library. The Media tab has none.
- The iPhone and iPad app. It builds. The iPhone Simulator is not signed in, so the tiles were not looked at there.

Checked in the Simulator on a Release build of the same code, ten opens with a capture of each. A Release build has no list of picks, so this is from the captures alone: on all ten, the Collections, Genres, Movies and Shows tiles show a landscape picture at its own shape under the library's name. None is stretched. Favorites is the plain tile.

## Release readiness

Where the Apple TV app stands for a first upload, as of 2026-12-05. M6 was started that afternoon and is waiting for the app record. See M6, the first upload.

### Done and checked

| What | Result | Source |
| --- | --- | --- |
| The Release configuration builds for Apple TV hardware | Pass. Built on 2026-12-05 with the command in `CLAUDE.md`, `-configuration Release` and `-destination "generic/platform=tvOS"`, signed for development with what is already on the Mac. Nothing was created in the developer account. The app is 105 MB before thinning | xcodebuild |
| Version | 1.0, build 1, display name Gratis, bundle identifier `com.daylinrockwood.gratis` | The built app's Info.plist |
| The Release build starts on the Apple TV | Pass. Installed over the debug build, sign in kept. Select on the Gratis icon, and a banner card had focus when first read 4.5 seconds later. Reading focus this way slows the app, so that is an upper bound | Real press, the accessibility tree read by the press runner |
| Home page in Release | Pass. A capture shows the tabs, a banner card outlined in acid with a trailer picture in it, and Continue Watching under it | One capture read |
| Open a title and play, in Release | Pass, twice. Down to a Continue Watching card, Select, focus on Play, Select, and the player opened. Back gave the title's page with focus on Play, and Back again the home page with focus on the card it was started from. The same from a banner card | Real presses, the accessibility tree |
| A picture plays in Release | Pass on one SDR episode. Two captures seven seconds apart show two different frames, the first with a subtitle line | Two captures read |
| About opens from Settings while signed in | Pass on the debug build of the same code. It shows Gratis, the maker line and the credit to Jellyfin and Swiftfin | Real presses, one capture read |

A Release build has no debug report. So there is no start wait, frame count, memory figure or tvOS display mode from it, and a capture was not taken during 2160p HDR playback. Every number elsewhere in this file is from a debug build, which is slower.

Nobody watched the TV, listened to it or held the remote.

### Not checked

- The M5 run on a Release build. It needs the debug report.
- VoiceOver on the Gratis views.
- The Trailers button on a title's page, which goes through the player Gratis changed.
- Whether the Connect screen asks for local network access with a blank reason on Apple TV. It shows only when the preset server cannot be reached.
- About on a Release build on the Apple TV, where it shows the version in place of the branch.

### Decided on 2026-12-05

Daylin decided these six that afternoon. Each line says what was done.

1. **Sign out after an hour in the background: the default is off.** One line in `SwiftfinDefaults.swift`. The switch is still in the app's settings. An install where the switch was never touched takes the new default. One where it was touched keeps what was chosen.
2. **Version 1.0, build 1 for the first upload.** The build number rises with every upload after it.
3. **Export compliance: `ITSAppUsesNonExemptEncryption` is NO in the first upload.** Daylin first made it a condition that the only encryption is standard HTTPS. It is not, see What the player's library holds. Told that, Daylin decided the same afternoon to set it to NO for the first upload, the same as upstream's iPhone app does with the same library. The key is in the Apple TV app's `Info.plist`. **This is to be looked at again with the decision on a public listing**, together with the licence of the player's library. See To look at again before a public listing.
4. **The name the server sees is `Gratis tvOS`.** One line in `JellyfinClient.swift`. The same line makes the iPhone app `Gratis iOS` and the iPad app `Gratis iPadOS`. The device id the app sends is unchanged, so the stored sign in still works.
5. **A privacy manifest now, the App Store privacy answers later.** Upstream already had a manifest with two API reasons. It now also states no tracking, no tracking domains and no collected data, and gives the reason for reading system uptime. Apple's pages ask for the privacy answers when an app is submitted to the App Store and do not name TestFlight. The first upload bore that out: App Store Connect took the build, processed it and gave it to an internal tester with no privacy answers given.
6. **The iPhone icon is the mark on an ink square.** That is what the draft pull request already has.

**What the player's library holds.** Read on 2026-12-05 from the `Libmpv` library that MPVUI 0.10.0 embeds in the Apple TV app, with `nm`, `strings` and `otool`. The package names it `Libmpv-GPL`. It is mpv 0.41.0 with FFmpeg.

- It does not use Apple's TLS. It links no Security framework. It carries its own: GnuTLS 3.8.11 with nettle, built into the library. FFmpeg's `https` goes through that.
- It also carries encryption that is not HTTPS: Samba's SMB client with NTLM, Kerberos and SMB3 encryption, RTMPE, SRTP and DTLS, FFmpeg's `crypto` protocol and AES for HLS, and MP4 common encryption.
- libbluray is in it without the AACS and BD+ libraries. There is no OpenSSL, no mbedTLS, no libdvdcss, no SSH and no DRM in the linked library.
- Everything found is a published standard algorithm in open source code. Nothing is proprietary.
- The app's own code asks the system for a SHA-1 hash for cache keys and nothing else. The server requests go through Apple's networking.
- Gratis plays from the server over http or https. No Gratis code names an `smb`, `rtmp` or `bluray` address. The code is in the app all the same.
- Upstream's iPhone app sets the key to false with the same library in it.

**To look at again before a public listing.** Two questions were set aside on 2026-12-05 for internal TestFlight testing and are open for anything wider.

- **Export compliance.** The key says the app uses no encryption that needs export documents. The reasoning for now: the first upload is for internal testers only, upstream ships the same library with the same answer, everything in the library is a published standard algorithm in open source code, and Gratis itself only talks to its server over http or https. Against that: the library does not use the system's TLS, it carries its own (GnuTLS with nettle), and it carries SMB, RTMPE, SRTP and DTLS code and MP4 common encryption that Gratis never calls. Apple's wording for the key covers the libraries an app links. Whether that still counts as exempt for a public app is a legal statement by Daylin and was not settled here.
- **The licence of the player's library.** MPVUI 0.10.0 names its binary `Libmpv-GPL`. Gratis and Swiftfin are under the Mozilla Public License 2.0. Whether a GPL build of mpv and FFmpeg can go on the App Store inside this app was not looked at. It does not bear on internal testing.

**Ending a session on the server.** Found the same day: nothing in upstream's app ever tells the server a user has signed out. Switch user keeps the user and its token so the user can be picked again. Deleting a user removed it from the app and left the token valid on the server and in the keychain. Since 2026-12-05 deleting a user also asks the server to end that session and removes the token from the keychain, in `Shared/Gratis/GratisServerSignOut.swift`. It is best effort: with no network the user is still deleted here and the session stays on the server. Switch user is unchanged.

**Checked for these changes on 2026-12-05.** Both schemes build for the Simulator and the Apple TV scheme builds for the device. On the Apple TV, a debug build, real remote presses from the press runner, nobody watching.

| What | Result | Source |
| --- | --- | --- |
| Start from the icon | Pass four times of five. A banner card had focus when read 3.3 to 7.2 seconds after Select, which is an upper bound. **The first start after the build was installed put focus on the Home tab, not on a banner card.** One Select moved it to the banner. The build was then installed again twice and both first starts put focus on a banner card. The build of `main` from before these changes, installed in between, also started once with focus on the Home tab. So it happens now and then on a first start after an install, with or without these changes. Why was not looked into | Real presses, the accessibility tree, one capture read |
| Open a title, Play, Back, Back | Pass. Select on a banner card gave focus to Play. Select on Play and the app reported its player screen up, still up six seconds later. Back gave Play, Back again the same banner card, and its trailer played | Real presses, the accessibility tree, the app's report |
| The name the server sees | `Gratis tvOS`, version 1.0 | A read of the signed in user's own sessions from the server, by the debug build's read only request |

Not checked.

- That the app stays signed in after more than an hour in the background. It needs the hour.
- Deleting a user with no network, where the session stays on the server. Deleting a user with the server reachable was run on the TestFlight build, see M6, the first upload.
- Whether App Store Connect accepts the privacy manifest. The player's library reads file and file system status itself and has no manifest of its own. A disk space reason was not added for it, because no approved reason describes what it does.
- Deleting a whole server still leaves its users' tokens valid on the server, as upstream does.

To look into later, by Daylin's word on 2026-12-05 and not that day: why the first start after an install sometimes puts focus on the Home tab and not on a banner card.

### For Daylin to decide

Each is left as upstream has it unless a line says otherwise.

1. **Sign out after an hour in the background.** Decided, see above.
2. **The version number.** Decided, see above.
3. **Export compliance.** Decided for the first upload, see above. Open again for a public listing.
4. **The name the server sees.** Decided, see above. The built product is still `Swiftfin.app`, which App Store Connect's build list may show.
5. **The accent picker.** Settings lets a viewer pick an accent other than acid.
6. **Experimental and Logs in Settings.** Both rows show in a Release build. Logs keeps the app's network requests on the device.
7. **Privacy.** The manifest is decided, see above. The App Privacy answers in App Store Connect wait for the decision on a public listing and must match the manifest. The app allows plain http to any address, as upstream does.
8. **Third party licences.** About credits Swiftfin and Jellyfin. Since 2026-12-14 About also has Licenses: the player library (MPVUI 0.10.0) and the 21 libraries built into its `Libmpv` framework, from the licence audit of 2026-12-13, each with its own notice and the full text of its licence, bundled in the app (`Shared/Gratis/Licences/Texts`). The other Swift packages the app links still have no notice there. Since 2026-12-16 the player library is Gratis's LGPL build of Libmpv (mpv `-Dgpl=false`, FFmpeg without `--enable-gpl`, on Apple's Secure Transport, a dynamic framework), so the list is MPVUI and 16 libraries: mpv is LGPL 2.1 or later, FFmpeg LGPL 3.0 or later, and Samba, GnuTLS, Nettle, GNU MP and OpenSSL are gone. The notices say the source is Gratis's fork of MPVUI (`gratis-mpvui`), public since 2026-12-17, release `0.10.0-gratis-lgpl.1`.
9. **Languages.** All 57 translations still ship, with the app's name swapped in. The other choice is English only.
10. **A public listing.** The server address is readable in the app's Info.plist, App Review would need an account on the server, and there are no Gratis screenshots. None of this applies to internal TestFlight testers.
11. **Marks that are not Gratis's.** The critic score is drawn with tomato symbols, and the shared catalog carries device and browser logos for the iPhone admin screens.
12. **A way to swipe from the Mac.** Asked on 2026-12-06. The press runner sends presses only, so nothing here can check how the player's focus behaves under a thumb on the touch surface. A remote control tool on the Mac that speaks Apple's Companion link can send swipes once it is paired. Pairing shows a code on the TV once and adds the Mac under Remote App and Devices in tvOS Settings. That changes a tvOS setting, so it waits for a yes. Until then the swipe fixes in Focus in the player with the touch surface are unchecked.

### M6, the first upload

Started on 2026-12-05 with Daylin's go ahead for the bundle ID, the app record, the distribution signing, the upload and an internal tester. No external testing, no App Review and no public listing.

Done, all by `xcodebuild` with the account signed in to Xcode. No password or code was asked for.

| Step | Result |
| --- | --- |
| Release archive of `main` for Apple TV | Made. Version 1.0, build 1, with the privacy manifest and the export compliance key in it |
| Bundle ID | `com.daylinrockwood.gratis` is registered as its own App ID. Xcode did it during the export |
| Distribution certificate | Xcode made a cloud managed Apple Distribution certificate, good for a year. There is no certificate file on the Mac |
| Provisioning profile | Xcode made the tvOS store profile for the bundle ID |
| Export for App Store Connect | Made. A signed `.ipa` of 40 MB, TestFlight internal testing only |
| App record | Daylin created it on 2026-12-05. The App Store name is "Gratis by Daylin Rockwood", because "Gratis" was taken. The name on the Apple TV stays Gratis |
| Upload | Sent on 2026-12-05 at 3:25 pm after the record existed. `xcodebuild` said the upload succeeded. It warned that the player's library, `Libmpv.framework`, has no symbol file in the archive, so a crash inside the library will not show its function names |
| Processing | Done by 3:34 pm, nine minutes later. Daylin put the build in an internal testing group and sent a capture of the invitation page with a redeem code |
| Export compliance and privacy answers | App Store Connect asked for neither. The key answers the first. The second is not needed for an internal tester |

`xcodebuild` does not create an app record, and neither does the App Store Connect API. Xcode's Distribute window and the App Store Connect website do. The session that ran this could not press buttons in Xcode's windows, because the Mac does not allow it to control other apps. So the record was Daylin's step.

The archive, the export and the two scripts are kept outside this repo. The export options hold the Team ID, so they are written to a temporary file and deleted.

**The TestFlight build on the Apple TV, 2026-12-05.** Real remote presses from the press runner, nobody watching. The TestFlight build is a Release build, so there is no debug report: results are the accessibility tree, captures, the app's own Logs page and what tvOS reports.

| What | Result | Source |
| --- | --- | --- |
| Redeem the code | TestFlight on the Apple TV showed only its welcome page, so the code was typed on the tvOS keyboard. The field held the eight letters before Redeem was pressed | Real presses, one capture read |
| Install | TestFlight asked whether to replace the installed app with the test version. Select on Install. About ten seconds later it showed "Gratis by Daylin Rockwood", version 1.0 build 1, expires in 90 days, with Open in focus | Real presses, the accessibility tree, one capture read |
| Open | Select on Open at 3:40:55 pm. Gratis was in front with a banner card in focus when read at 3:41 pm, with the Continue Watching and Next Up rows on the page. It was still signed in: replacing the debug build kept the app's data | Real presses, the accessibility tree, tvOS's process list |
| Delete the user | Settings, Switch user, then Select held for 1.5 seconds on the user's tile. A menu with Delete came up, then an alert asking to confirm, with focus on Cancel. Right, then Select on Delete at 3:44:30 pm. The picker then held only Add user | Real presses, the accessibility tree, two captures read |
| The server ending the session | The app's Logs page lists `POST /Sessions/Logout` at 3:44:31 pm, answered `204 No Content` in 47 ms. This was the first run of that code anywhere | The app's own log, read from the accessibility tree |
| Quick Connect | Add user, then Quick Connect on the sign in page. The page showed a six digit code when read at 3:45:24 pm. It was given to Daylin in the session. When read at 3:45:38 pm the code page was gone and the home page was up with a banner card in focus. No duplicate user alert came up | Real presses, the accessibility tree |
| Who is signed in | The Settings tab shows the same user name as before | The accessibility tree |

**How the Apple TV was left.** At 3:51 pm: the TestFlight build of Gratis 1.0 build 1 installed and in front, signed in, on its home page with a banner card in focus. That card's trailer was playing in the 3:49 pm and 3:50 pm captures. In the 3:51 pm capture the still and the synopsis were back, so the trailer had finished and nothing was playing. A trailer has no sound and plays once. The press runner was uninstalled and tvOS lists Gratis as running. No tvOS setting was read or changed in this pass. The TestFlight app is still installed and was left open behind Gratis.

**Not checked.**

- That the old key is refused by the server. The server answered the sign out with 204 and Jellyfin removes the token on that call, by a read of its source. No request was made with the old key to see it refused. The server's dashboard lists the devices and keys it still holds.
- Who approved the Quick Connect code. The tools see only that the sign in went through, about ten seconds after the code was posted in the session.
- A TestFlight install onto an Apple TV that has never had Gratis. This one replaced a debug build and kept its data.
- A crash report from this build, with the symbol file warning in mind.

**What no tool here can know.** Whether the TV was on, how the TestFlight pages or the app looked on the television, and whether anything was heard.

M6 is done as the roadmap defines it: the TestFlight build runs on the Apple TV and signs in. No external testing, no App Review and no public listing were started.

## Gratis for Mac

The Mac app is the iPhone and iPad target built with Mac Catalyst, with the interface set to Optimize for Mac. One target and one set of pages serve the phone, the iPad and the Mac. What only the Mac needs is in `Swiftfin/Gratis/Mac`.

### Why Catalyst

| Way | Why not |
| --- | --- |
| The iPad app as it is | It runs on a Mac only from the App Store or TestFlight, in an iPad's window, with no menus of its own |
| A native macOS target | About 150 files use UIKit, every pair of `os(iOS)` and `os(tvOS)` needs a third branch, and three packages have no macOS version. Each upstream update would cost that again |
| A fork of a Jellyfin desktop client | The desktop client is the web page in a browser frame. None of the Gratis Apple code would be used |

### Building it

```
xcodebuild -project Swiftfin.xcodeproj -scheme Swiftfin \
  -destination "platform=macOS,arch=arm64,variant=Mac Catalyst" build
```

The player library needs a Mac Catalyst slice. The published release, `0.10.0-gratis-lgpl.1`, has slices for iOS and tvOS only, so this build fails to link until a release with a Mac slice is out. The Mac results below were made with a slice built on the Mac from the same sources.

macOS opens the keychain only to an app signed with a provisioning profile. A build signed to run locally keeps its sign-in in a file inside its own sandbox container, in debug builds and in a Release build made with `GRATIS_LOCAL_COPY`. Other Release builds use the keychain only. See `GratisMacKeychain.swift`. A `GRATIS_LOCAL_COPY` build also keeps the server preset, so it opens at sign in. That makes it a private copy: give it its own bundle identifier, sign it without the hardened runtime (which refuses the player's framework when nothing carries a team), and never publish it.

### How it behaves

- **Window**: no title, the pages in the window's bar, ink to the edges, at least 860 by 560. While a film plays the tabs are away, and the close, minimise and zoom buttons go with the player's controls. Closing the window ends the film and quits the app.
- **Mouse in the player**: one click plays or pauses, a double click goes in or out of full screen, a move brings the controls up. The pointer hides with the controls.
- **Mouse on the pages**: arrows at both ends of a row of cards, because a mouse wheel does not scroll sideways. A card comes forward a little under the pointer.
- **Keys in the player**: space plays or pauses, left and right jump, up and down change the volume, M mutes, S skips an intro, recap or credits, F is full screen, Z fills the screen, Escape leaves full screen and then the player. Command with left and right goes to the previous and next item.
- **Keys on the pages**: Command 1 Home, Command 2 Media, Command F Search with the field ready to type in, Command [ back, Command , Settings.
- **Not there**: Google Cast and Picture in Picture. Neither library has a Catalyst version.

### How it looks

A Mac build of an iPad app comes in the Mac's own greys: its switch for tabs, its form rows, its buttons, its menus. None of that is left. The colors are those of the Gratis website's theme, and `GratisMacPalette.swift` is the one place for them.

- **Colors**: `GratisMacPalette.install()` answers for UIKit's system backgrounds, fills, labels and separators, and for the backgrounds of form rows, so upstream's pages take the Gratis surfaces without a change in them. The window is always dark, so Settings has no Appearance and no Accent color on the Mac.
- **The Mac's own accent** (menus, selected text) is `gratis-mac-accent`, a darker acid, because AppKit draws white words on it. It is named in `Swiftfin/Resources/Mac/Mac-Info.plist`.
- **Bar**: `GratisMacToolbar.swift` draws the mark, the maker line, the pages and the user's picture, which opens Settings. It is a real toolbar, so an empty place moves the window. The maker line goes when the window is under 1040 wide. The pages before sign in have no bar. `GratisMacBarShade` puts ink under it, so it can be read over a picture.
- **Sign in**: `GratisMacSignIn.swift` has the website's page: the lockup, the users, the panel, the server's disclaimer and the maker line. A copy with a server in it opens straight there.
- **Media**: every library with its own Gratis art. **Search**: a question and titles to pick from until something is typed.
- **A title's page**: the picture ends in ink, not in a color taken from it, and every button of the row has the same shape.
- **Spinners, progress and favorites** are acid.

### Upstream files the Mac app touches

| File | Why |
| --- | --- |
| `Swiftfin.xcodeproj/project.pbxproj` | Mac Catalyst is on for the iPhone and iPad target, with the Mac's own plist, entitlements, product name and build number. Google Cast, OpenGL ES and BlurHashKit are linked on iOS only |
| `Swiftfin/App/SwiftfinApp.swift` | The window's look, size and colors, the menu bar, and bars that stay in the page |
| `Shared/Coordinators/Navigation/NavigationInjectionView.swift` | Ink behind pages, a page's size for sheets and no grey button bezels, in the Mac app only |
| `Shared/Coordinators/Tabs/MainTabView.swift` | Hands its tabs to the menu bar and the window's bar, hides the Mac's own switch for them, and puts ink under the bar |
| `Shared/Coordinators/Tabs/TabItem.swift` | The Media tab opens `GratisMacMediaPage` |
| `Shared/Coordinators/Root/ThemePreferencesEnvironment.swift`, `Shared/Views/SettingsView/SettingsView.swift` | Always dark and acid on a Mac, so neither is offered |
| `Shared/Views/SelectUserView/SelectUserView.swift`, `Shared/Views/UserSignInView.swift`, `Shared/Views/QuickConnectView.swift` | The Mac's pages for choosing a user, signing in and the Quick Connect code |
| `Shared/Views/SearchView.swift` | `GratisMacSuggestions` before anything is typed |
| `Shared/Components/UserProfileRow.swift` | Room around the user's row in Settings |
| `Shared/Views/ItemView/Components/Headers/RegularEnhancedHeaderContentGroup.swift`, `Shared/Views/ItemView/Components/ScrollViews/BlurredNavigationBarScrollView.swift` | Ink behind a title's words and under the bar in place of upstream's blur |
| `Shared/Views/ItemView/Components/ActionButtons/PlaybackActionButton.swift`, `Shared/Views/ItemView/Components/ActionButtons/TrailersActionButton.swift` | The row's two menus have the shape of its buttons |
| `Shared/Components/ButtonStyles/SupplementActionButtonStyle.swift`, `Shared/Components/ButtonStyles/CapsuleButtonStyle.swift`, `Shared/Objects/MediaPlayerManager/Supplements/Components/PlaybackAdjustmentSlider.swift`, `Shared/Views/VideoPlayer/Components/VideoPlayer+OverlayActions.swift` | `Color.gratisHighlight`: acid on a Mac, white as before everywhere else |
| `Shared/Extensions/ViewExtensions/Backport/GlassEffect.swift` | `GratisMacGlass`, a Gratis surface in place of glass |
| `Shared/Objects/ItemActionButton.swift`, `Shared/Components/PosterIndicators/PosterIndicatorsOverlay.swift` | `Color.gratisFavorite`: acid on a Mac, pink as before everywhere else |
| `Swiftfin/Views/VideoPlayer/PlaybackControls/Components/PlaybackProgress.swift` | The film's progress is acid |
| `Shared/Views/VideoPlayer/Components/Toolbar/OverlayButtonStyle.swift`, `Swiftfin/Views/VideoPlayer/PlaybackControls/Components/PlaybackButtons.swift` | `GratisMacPlayerButton`: play is acid and the jumps have a Gratis surface |
| `Shared/Components/PosterHStack.swift`, `Shared/Objects/ContentGroup/SeriesEpisodeContentGroup/SeriesEpisodeContentGroup+EpisodeCollection.swift` | `gratisRowArrows()`, the arrows on a row of cards |
| `Shared/Components/PosterButton.swift` | `gratisPointerLift()`, a card under the pointer |
| `Shared/Components/BaseItemDtoPosterLabel.swift`, `Shared/Views/ItemView/Components/ItemView+Description.swift`, `Shared/Views/ItemView/Components/ItemView+MetadataHStack.swift`, `Shared/Views/ItemView/Components/PlayButton.swift`, `Shared/Objects/ContentGroup/SeriesEpisodeContentGroup/SeriesEpisodeContentGroup+EpisodeCard.swift` | `gratisFootnote` and `gratisCaption` in place of the footnote and caption fonts, which are ten points on a Mac. The same fonts as before everywhere else |
| `Shared/Components/ImageView.swift`, `Shared/Components/PosterImage.swift` | The soft placeholder of a picture is drawn by `GratisMacBlurHash`, because BlurHashKit does not build for Catalyst |
| `Shared/Extensions/UIDevice.swift` | A Mac counts as an iPad for layout, and tells the server its platform is macOS |
| `Shared/Services/Keychain.swift` | The Mac's keychain is `GratisMacKeychain` |
| `Shared/Objects/NetworkConnectionContext.swift` | Reads no mobile network details on a Mac |
| `Shared/Views/SettingsView/ExperimentalSettingsView.swift`, `Swiftfin/Objects/Chromecast/ChromecastController.swift`, `Swiftfin/Objects/Chromecast/ChromecastMediaPlayer.swift`, `Swiftfin/Views/VideoPlayer/PlaybackDestinationActionButton.swift` | No Google Cast on a Mac |
| `Shared/Views/VideoPlayer/Components/Toolbar/ActionButtons/VideoPlayer+ActionButtons.swift` | No gesture lock and no Picture in Picture on a Mac |
| `Shared/Views/VideoPlayer/Container/VideoPlayer+Container.swift` | `GratisMacPlayerPointer`, what the pointer does in the player |
| `Swiftfin/Views/VideoPlayer/Gestures/VideoPlayerContainerView+TapGesture.swift`, `Swiftfin/Views/VideoPlayer/Gestures/VideoPlayerContainerView+PanGesture.swift` | A click goes to `GratisMacPlayer`, and a drag does nothing |
| `Swiftfin/Views/VideoPlayer/VideoPlayer+KeyCommands.swift` | The keys are in the menu bar on a Mac |
| `Translations/en.lproj/Localizable.strings`, `Shared/Strings/Strings.swift` | The Mac app's own words, `gratisMac...` |

### Checking it with nobody at the Mac

A debug build takes steps from a script. Launch it with `-GratisDebugDir <folder>` and see `GratisMacDebug.swift` for the steps. Keys go through the menu bar as real ones do. Presses are made inside UIKit, because UIKit on the Mac ignores mouse events that did not come from the window server. So a real mouse, hovering and a trackpad are not covered by it.

### Mac checks

Run on 2026-12-26 on a Mac mini (M4) with macOS 27.3.1, as the test account, from the app's own pictures and the player's own report. **Nobody watched, listened or used a mouse.** The monitor there has no HDR.

| What | Result |
| --- | --- |
| Sign in with Quick Connect | Works |
| Home page | Banner with its trailer, Continue Watching, Next Up, My Media, the server's rows and both request rows, in the order the iPhone and iPad have |
| Request question | Opens, and with the debug answer turns to Requested and the card leaves the row. Nothing was sent |
| Row arrows, cards, headings, the title page and its Play button, Settings | Work with presses made inside UIKit |
| Film, 1080p H.264 | Plays without converting, decoded by the Mac's hardware, with subtitles |
| Film, 4K HEVC with Dolby Vision and HDR10+, 5.1 | Plays without converting, decoded by the Mac's hardware. The surround track goes to the system as it is |
| In scene | Four actors with portraits on the film used for it on the other platforms |
| Skip Intro | The button comes up in the segment, and S skips to its end |
| Keys, sent through the menu bar: space, the four arrows, M, S, F, Z, Escape, Command 1, 2, F, [, comma and W | Work. Speed, next and previous item and the menus themselves were not tried |
| Full screen | In and out with F, a double press and Escape |
| Closing the window during a film | With the red button and with Command W the film stops, then the app quits |
| Display sleep | The display is kept awake while a film plays, as macOS reports it |
| The Gratis look, seen in the app's own pictures | First start, sign in, choosing a user, Home, Media, Search and its filters, a title's page at rest and scrolled, the player and its Info, Settings and ten pages under it, in a window of 1280 by 832 and the first few again at 900 by 640. No page in the Mac's greys was left among them |
| Signing out and in again | The bar goes with the user and comes back |

Not checked: how menus that open from the page look, the pages for managing a server and live TV, how HDR looks, sound by ear, surround over HDMI, a real mouse and trackpad, an Intel Mac, and a build signed for the App Store or TestFlight.

## Upstream updates

| Date | From | To | Notes |
| --- | --- | --- | --- |
