import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_pt.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('pt'),
  ];

  /// No description provided for @tagline.
  ///
  /// In en, this message translates to:
  /// **'Combine your backups into one.'**
  String get tagline;

  /// No description provided for @exploreTitle.
  ///
  /// In en, this message translates to:
  /// **'Explore Notes'**
  String get exploreTitle;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @dropHere.
  ///
  /// In en, this message translates to:
  /// **'Drop .jwlibrary backups anywhere'**
  String get dropHere;

  /// No description provided for @addMoreFiles.
  ///
  /// In en, this message translates to:
  /// **'Add more backup files'**
  String get addMoreFiles;

  /// No description provided for @tapToAdd.
  ///
  /// In en, this message translates to:
  /// **'Tap to add your backup files'**
  String get tapToAdd;

  /// No description provided for @clickToAdd.
  ///
  /// In en, this message translates to:
  /// **'Click to add your backup files'**
  String get clickToAdd;

  /// No description provided for @jwlibraryFiles.
  ///
  /// In en, this message translates to:
  /// **'.jwlibrary files'**
  String get jwlibraryFiles;

  /// No description provided for @addTwoToStart.
  ///
  /// In en, this message translates to:
  /// **'Add two or more backups to get started.'**
  String get addTwoToStart;

  /// No description provided for @newest.
  ///
  /// In en, this message translates to:
  /// **'Newest'**
  String get newest;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @mergeAddMore.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Add 1 more to merge} other{Add {count} more to merge}}'**
  String mergeAddMore(int count);

  /// No description provided for @mergeBackups.
  ///
  /// In en, this message translates to:
  /// **'Merge {count} backups'**
  String mergeBackups(int count);

  /// No description provided for @merging.
  ///
  /// In en, this message translates to:
  /// **'Merging your backups...'**
  String get merging;

  /// No description provided for @fewSeconds.
  ///
  /// In en, this message translates to:
  /// **'This usually takes a few seconds.'**
  String get fewSeconds;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @stageStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting...'**
  String get stageStarting;

  /// No description provided for @stageReading.
  ///
  /// In en, this message translates to:
  /// **'Reading {file}'**
  String stageReading(String file);

  /// No description provided for @stageMerging.
  ///
  /// In en, this message translates to:
  /// **'Adding {file}'**
  String stageMerging(String file);

  /// No description provided for @stageChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the result...'**
  String get stageChecking;

  /// No description provided for @stagePacking.
  ///
  /// In en, this message translates to:
  /// **'Making your new backup...'**
  String get stagePacking;

  /// No description provided for @readyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your merged backup is ready!'**
  String get readyTitle;

  /// No description provided for @combined.
  ///
  /// In en, this message translates to:
  /// **'Your older backups are now combined with your newest one.'**
  String get combined;

  /// No description provided for @nothingNew.
  ///
  /// In en, this message translates to:
  /// **'Your newest backup already had everything.'**
  String get nothingNew;

  /// No description provided for @itHolds.
  ///
  /// In en, this message translates to:
  /// **'It holds {notes} and {highlights}.'**
  String itHolds(String notes, String highlights);

  /// No description provided for @noteCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note} other{{count} notes}}'**
  String noteCount(int count);

  /// No description provided for @highlightCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 highlight} other{{count} highlights}}'**
  String highlightCount(int count);

  /// No description provided for @damagedTitle.
  ///
  /// In en, this message translates to:
  /// **'This merged backup can\'t be used'**
  String get damagedTitle;

  /// No description provided for @damagedText.
  ///
  /// In en, this message translates to:
  /// **'The new file didn\'t pass its final check, so it can\'t be saved. Your original backups were not changed. Try again, or use other backup files.'**
  String get damagedText;

  /// No description provided for @catNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get catNotes;

  /// No description provided for @catHighlights.
  ///
  /// In en, this message translates to:
  /// **'Highlights'**
  String get catHighlights;

  /// No description provided for @catBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get catBookmarks;

  /// No description provided for @catAnswers.
  ///
  /// In en, this message translates to:
  /// **'Typed answers'**
  String get catAnswers;

  /// No description provided for @catTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get catTags;

  /// No description provided for @catTagged.
  ///
  /// In en, this message translates to:
  /// **'Items with a tag'**
  String get catTagged;

  /// No description provided for @catPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Playlists'**
  String get catPlaylists;

  /// No description provided for @catPlaylistItems.
  ///
  /// In en, this message translates to:
  /// **'Playlist items'**
  String get catPlaylistItems;

  /// No description provided for @catMedia.
  ///
  /// In en, this message translates to:
  /// **'Photos and other files'**
  String get catMedia;

  /// No description provided for @added.
  ///
  /// In en, this message translates to:
  /// **'{count} added'**
  String added(int count);

  /// No description provided for @updated.
  ///
  /// In en, this message translates to:
  /// **'{count} updated'**
  String updated(int count);

  /// No description provided for @goodToKnow.
  ///
  /// In en, this message translates to:
  /// **'Good to know'**
  String get goodToKnow;

  /// No description provided for @noticeNotesDiffer.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note was different in your backups. The newest version was kept.} other{{count} notes were different in your backups. The newest version was kept.}}'**
  String noticeNotesDiffer(int count);

  /// No description provided for @noticeAnswersDiffer.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 typed answer was different. The one in your newer backup was kept.} other{{count} typed answers were different. The ones in your newer backup were kept.}}'**
  String noticeAnswersDiffer(int count);

  /// No description provided for @noticeHighlightsCombined.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 highlight was on the same words twice. It is now one, in the color from your newer backup.} other{{count} highlights were on the same words twice. They are now one each, in the color from your newer backup.}}'**
  String noticeHighlightsCombined(int count);

  /// No description provided for @noticeBookmarksFull.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 bookmark did not fit. JW Library has room for 10 in each publication.} other{{count} bookmarks did not fit. JW Library has room for 10 in each publication.}}'**
  String noticeBookmarksFull(int count);

  /// No description provided for @noticeHighlightsSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 highlight could not be added, because its place was not found.} other{{count} highlights could not be added, because their place was not found.}}'**
  String noticeHighlightsSkipped(int count);

  /// No description provided for @noticeNotesDetached.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note was kept, but without the highlight or place it belonged to.} other{{count} notes were kept, but without the highlight or place they belonged to.}}'**
  String noticeNotesDetached(int count);

  /// No description provided for @noticePlaylistsSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{The playlists in 1 older backup could not be added.} other{The playlists in {count} older backups could not be added.}}'**
  String noticePlaylistsSkipped(int count);

  /// No description provided for @noticeMediaMissing.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo or other file was missing from every backup.} other{{count} photos or other files were missing from every backup.}}'**
  String noticeMediaMissing(int count);

  /// No description provided for @noticeDataLeftOut.
  ///
  /// In en, this message translates to:
  /// **'Some information could not be added, because your newest backup has no place for it. The details say which.'**
  String get noticeDataLeftOut;

  /// No description provided for @showDetails.
  ///
  /// In en, this message translates to:
  /// **'Show details'**
  String get showDetails;

  /// No description provided for @hideDetails.
  ///
  /// In en, this message translates to:
  /// **'Hide details'**
  String get hideDetails;

  /// No description provided for @chooseWhereToSave.
  ///
  /// In en, this message translates to:
  /// **'Choose where to save it'**
  String get chooseWhereToSave;

  /// No description provided for @saveFailed.
  ///
  /// In en, this message translates to:
  /// **'It wasn\'t saved. Your merged backup is still here: check that there is free space, or choose another folder, and try again.'**
  String get saveFailed;

  /// No description provided for @savedAs.
  ///
  /// In en, this message translates to:
  /// **'Saved as {name}'**
  String savedAs(String name);

  /// No description provided for @savedOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Saved to your device.'**
  String get savedOnDevice;

  /// No description provided for @savedTo.
  ///
  /// In en, this message translates to:
  /// **'Saved to:\n{path}'**
  String savedTo(String path);

  /// No description provided for @startNewMerge.
  ///
  /// In en, this message translates to:
  /// **'Start a new merge'**
  String get startNewMerge;

  /// No description provided for @nextTitle.
  ///
  /// In en, this message translates to:
  /// **'What to do next'**
  String get nextTitle;

  /// No description provided for @next1.
  ///
  /// In en, this message translates to:
  /// **'Open *JW Library* on this device.'**
  String get next1;

  /// No description provided for @next2.
  ///
  /// In en, this message translates to:
  /// **'Choose *Personal Study*, then *Backup and Restore*.'**
  String get next2;

  /// No description provided for @next3.
  ///
  /// In en, this message translates to:
  /// **'Choose *Restore a Backup* and pick the file you just saved.'**
  String get next3;

  /// No description provided for @next4.
  ///
  /// In en, this message translates to:
  /// **'Send the same file to your other devices and restore it there too. Then they all match.'**
  String get next4;

  /// No description provided for @nextWarning.
  ///
  /// In en, this message translates to:
  /// **'Restoring replaces what is in JW Library now. If you added anything since you made your backups, make a new backup and merge again first.'**
  String get nextWarning;

  /// No description provided for @sendToDevice.
  ///
  /// In en, this message translates to:
  /// **'Send to another device'**
  String get sendToDevice;

  /// No description provided for @shareFailed.
  ///
  /// In en, this message translates to:
  /// **'Sharing didn\'t open. Your backup is still saved on this device.'**
  String get shareFailed;

  /// No description provided for @showInFolder.
  ///
  /// In en, this message translates to:
  /// **'Show the file in its folder'**
  String get showInFolder;

  /// No description provided for @wentWrong.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get wentWrong;

  /// No description provided for @originalsSafe.
  ///
  /// In en, this message translates to:
  /// **'Your original backup files were not changed.'**
  String get originalsSafe;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @errorBadBackup.
  ///
  /// In en, this message translates to:
  /// **'\"{file}\" isn\'t a JW Library backup, or it is damaged. Remove it and try again.'**
  String errorBadBackup(String file);

  /// No description provided for @errorNewer.
  ///
  /// In en, this message translates to:
  /// **'\"{file}\" comes from a newer version of JW Library than this version of JW Fusion supports. The merge was stopped so that nothing gets lost. A JW Fusion update that supports it is coming. Keep your backups, update JW Fusion when it is available, then merge again.'**
  String errorNewer(String file);

  /// No description provided for @errorMerge.
  ///
  /// In en, this message translates to:
  /// **'Your backups could not be merged. Please try again.'**
  String get errorMerge;

  /// No description provided for @errorGone.
  ///
  /// In en, this message translates to:
  /// **'The merged file is no longer available. Please merge again.'**
  String get errorGone;

  /// No description provided for @skippedType.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file was skipped. Only .jwlibrary backups work here.} other{{count} files were skipped. Only .jwlibrary backups work here.}}'**
  String skippedType(int count);

  /// No description provided for @skippedSame.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Skipped 1 file, because it is the same as one in your list.} other{Skipped {count} files, because they are the same as ones in your list.}}'**
  String skippedSame(int count);

  /// No description provided for @skippedInvalid.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file wasn\'t added. It doesn\'t look like a JW Library backup.} other{{count} files weren\'t added. They don\'t look like JW Library backups.}}'**
  String skippedInvalid(int count);

  /// No description provided for @receivedBusy.
  ///
  /// In en, this message translates to:
  /// **'Finish or save this merge first, then share the backup again.'**
  String get receivedBusy;

  /// No description provided for @findLink.
  ///
  /// In en, this message translates to:
  /// **'Can\'t find your backup?'**
  String get findLink;

  /// No description provided for @findTitle.
  ///
  /// In en, this message translates to:
  /// **'Find your backup'**
  String get findTitle;

  /// No description provided for @findEnding.
  ///
  /// In en, this message translates to:
  /// **'Backup file names end in .jwlibrary.'**
  String get findEnding;

  /// No description provided for @findMobile1.
  ///
  /// In en, this message translates to:
  /// **'Close this and tap the button to add or select a backup. Your files open.'**
  String get findMobile1;

  /// No description provided for @findMobile2.
  ///
  /// In en, this message translates to:
  /// **'Tap the *magnifying glass* near the top and type *jwlibrary*.'**
  String get findMobile2;

  /// No description provided for @findMobile3.
  ///
  /// In en, this message translates to:
  /// **'Nothing there? Tap the *three lines* in the top corner to look somewhere else, such as *Downloads* or your phone\'s name.'**
  String get findMobile3;

  /// No description provided for @findPc1.
  ///
  /// In en, this message translates to:
  /// **'Close this and click the button to add or select a backup. Your files open.'**
  String get findPc1;

  /// No description provided for @findPc2.
  ///
  /// In en, this message translates to:
  /// **'Choose *Downloads* on the left side.'**
  String get findPc2;

  /// No description provided for @findPc3.
  ///
  /// In en, this message translates to:
  /// **'Nothing there? Choose *This PC* on the left, then type *jwlibrary* in the search box at the top right. This can take a few minutes.'**
  String get findPc3;

  /// No description provided for @findStill.
  ///
  /// In en, this message translates to:
  /// **'Still not there?'**
  String get findStill;

  /// No description provided for @findStill1.
  ///
  /// In en, this message translates to:
  /// **'Open JW Library and choose *Personal Study*, then *Backup and Restore*, then *Create a Backup*. Save it in Downloads.'**
  String get findStill1;

  /// No description provided for @findStill2.
  ///
  /// In en, this message translates to:
  /// **'Is the backup on another device? Send it to this one first. Emailing it to yourself is an easy way.'**
  String get findStill2;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @updateReady.
  ///
  /// In en, this message translates to:
  /// **'JW Fusion {version} is ready to download. It is free, and your backups stay as they are.'**
  String updateReady(String version);

  /// No description provided for @updateOpening.
  ///
  /// In en, this message translates to:
  /// **'The download is opening in your web browser. When it finishes, open the downloaded file and follow the steps.\n\nIf Windows says \"Windows protected your PC\", choose \"More info\", then \"Run anyway\".'**
  String get updateOpening;

  /// No description provided for @updateNoBrowser.
  ///
  /// In en, this message translates to:
  /// **'Your web browser did not open. To get the update, open your browser and go to jwfusion.org.'**
  String get updateNoBrowser;

  /// No description provided for @updateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updateAvailable;

  /// No description provided for @downloadUpdate.
  ///
  /// In en, this message translates to:
  /// **'Download update'**
  String get downloadUpdate;

  /// No description provided for @notNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @checkUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkUpdates;

  /// No description provided for @checkUpdatesHint.
  ///
  /// In en, this message translates to:
  /// **'See if you have the latest version.'**
  String get checkUpdatesHint;

  /// No description provided for @checking.
  ///
  /// In en, this message translates to:
  /// **'Checking...'**
  String get checking;

  /// No description provided for @upToDate.
  ///
  /// In en, this message translates to:
  /// **'You\'re on the latest version.'**
  String get upToDate;

  /// No description provided for @checkFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check. Make sure you\'re connected to the internet, then try again.'**
  String get checkFailed;

  /// No description provided for @checkPlay.
  ///
  /// In en, this message translates to:
  /// **'Check on Google Play'**
  String get checkPlay;

  /// No description provided for @checkPlayHint.
  ///
  /// In en, this message translates to:
  /// **'If you see an Update button there, a newer version is ready.'**
  String get checkPlayHint;

  /// No description provided for @playFailed.
  ///
  /// In en, this message translates to:
  /// **'Google Play didn\'t open. Open the Play Store app and search for JW Fusion.'**
  String get playFailed;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String version(String version);

  /// No description provided for @buildCopy.
  ///
  /// In en, this message translates to:
  /// **'Build {build}. Tap to copy.'**
  String buildCopy(String build);

  /// No description provided for @versionCopied.
  ///
  /// In en, this message translates to:
  /// **'Version copied'**
  String get versionCopied;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @matchDevice.
  ///
  /// In en, this message translates to:
  /// **'Match my device'**
  String get matchDevice;

  /// No description provided for @light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// No description provided for @dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @howItWorks.
  ///
  /// In en, this message translates to:
  /// **'How it works'**
  String get howItWorks;

  /// No description provided for @howItWorksHint.
  ///
  /// In en, this message translates to:
  /// **'The three steps, and what is kept.'**
  String get howItWorksHint;

  /// No description provided for @how1.
  ///
  /// In en, this message translates to:
  /// **'*Pick your backups.* Add two or more .jwlibrary files, from this device or another one.'**
  String get how1;

  /// No description provided for @how2.
  ///
  /// In en, this message translates to:
  /// **'*Merge them.* JW Fusion combines them into one new file. Your original files are never changed.'**
  String get how2;

  /// No description provided for @how3.
  ///
  /// In en, this message translates to:
  /// **'*Save the result.* Then restore it in JW Library, like any other backup.'**
  String get how3;

  /// No description provided for @howKept.
  ///
  /// In en, this message translates to:
  /// **'What is kept'**
  String get howKept;

  /// No description provided for @howKeptText.
  ///
  /// In en, this message translates to:
  /// **'The notes, highlights, bookmarks, tags and playlists from all your backups are put together. If a note is different in two of them, the newest version is kept.\n\nSomething you deleted on one device comes back if another backup still has it.'**
  String get howKeptText;

  /// No description provided for @legal.
  ///
  /// In en, this message translates to:
  /// **'JW Fusion is an independent, unofficial tool and is not affiliated with or endorsed by the Watch Tower Bible and Tract Society of Pennsylvania. \"JW Library\" is their trademark. All merging happens on this device. Nothing is uploaded.'**
  String get legal;

  /// No description provided for @legalWindows.
  ///
  /// In en, this message translates to:
  /// **'When it opens, and when you choose \"Check for updates\", JW Fusion asks jwfusion.org for the newest version. Nothing about you or your backups is sent.'**
  String get legalWindows;

  /// No description provided for @exploreHeading.
  ///
  /// In en, this message translates to:
  /// **'Browse a backup without merging it'**
  String get exploreHeading;

  /// No description provided for @exploreIntro.
  ///
  /// In en, this message translates to:
  /// **'Open one backup to read, search and save its notes. Nothing is changed or uploaded.'**
  String get exploreIntro;

  /// No description provided for @chooseBackup.
  ///
  /// In en, this message translates to:
  /// **'Choose a backup'**
  String get chooseBackup;

  /// No description provided for @readingBackup.
  ///
  /// In en, this message translates to:
  /// **'Reading backup...'**
  String get readingBackup;

  /// No description provided for @exploreWrongType.
  ///
  /// In en, this message translates to:
  /// **'Please choose a .jwlibrary backup file.'**
  String get exploreWrongType;

  /// No description provided for @exploreInvalid.
  ///
  /// In en, this message translates to:
  /// **'That file doesn\'t look like a JW Library backup.'**
  String get exploreInvalid;

  /// No description provided for @exploreGone.
  ///
  /// In en, this message translates to:
  /// **'That file could not be opened. It may have moved or been deleted.'**
  String get exploreGone;

  /// No description provided for @exploreUnreadable.
  ///
  /// In en, this message translates to:
  /// **'That backup could not be read. Please try another file.'**
  String get exploreUnreadable;

  /// No description provided for @exploreEmpty.
  ///
  /// In en, this message translates to:
  /// **'This backup has no notes in it.'**
  String get exploreEmpty;

  /// No description provided for @changeFile.
  ///
  /// In en, this message translates to:
  /// **'Change file'**
  String get changeFile;

  /// No description provided for @searchNotes.
  ///
  /// In en, this message translates to:
  /// **'Search your notes'**
  String get searchNotes;

  /// No description provided for @clearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get clearSearch;

  /// No description provided for @matchCount.
  ///
  /// In en, this message translates to:
  /// **'{shown} of {total} match'**
  String matchCount(int shown, String total);

  /// No description provided for @expandAll.
  ///
  /// In en, this message translates to:
  /// **'Expand all'**
  String get expandAll;

  /// No description provided for @collapseAll.
  ///
  /// In en, this message translates to:
  /// **'Collapse all'**
  String get collapseAll;

  /// No description provided for @noMatches.
  ///
  /// In en, this message translates to:
  /// **'No notes match your search.'**
  String get noMatches;

  /// No description provided for @noPlace.
  ///
  /// In en, this message translates to:
  /// **'Notes without a place'**
  String get noPlace;

  /// No description provided for @showMore.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get showMore;

  /// No description provided for @showLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get showLess;

  /// No description provided for @exportHint.
  ///
  /// In en, this message translates to:
  /// **'Save the notes shown above as a file. Search first to save only some of them.'**
  String get exportHint;

  /// No description provided for @exportMarkdown.
  ///
  /// In en, this message translates to:
  /// **'Text (Markdown)'**
  String get exportMarkdown;

  /// No description provided for @exportCsv.
  ///
  /// In en, this message translates to:
  /// **'Spreadsheet (CSV)'**
  String get exportCsv;

  /// No description provided for @exportJson.
  ///
  /// In en, this message translates to:
  /// **'Data (JSON)'**
  String get exportJson;

  /// No description provided for @exportSaved.
  ///
  /// In en, this message translates to:
  /// **'Your notes were saved.'**
  String get exportSaved;

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'The notes weren\'t saved. Check that there is free space, or choose another folder, and try again.'**
  String get exportFailed;

  /// No description provided for @dialogPickMany.
  ///
  /// In en, this message translates to:
  /// **'Choose your backup files'**
  String get dialogPickMany;

  /// No description provided for @dialogSave.
  ///
  /// In en, this message translates to:
  /// **'Save your merged backup'**
  String get dialogSave;

  /// No description provided for @dialogSaveNotes.
  ///
  /// In en, this message translates to:
  /// **'Save your notes'**
  String get dialogSaveNotes;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es', 'pt'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'pt':
      return AppLocalizationsPt();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
