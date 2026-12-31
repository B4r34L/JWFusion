// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get tagline => 'Combine your backups into one.';

  @override
  String get exploreTitle => 'Explore Notes';

  @override
  String get settings => 'Settings';

  @override
  String get dropHere => 'Drop .jwlibrary backups anywhere';

  @override
  String get addMoreFiles => 'Add more backup files';

  @override
  String get tapToAdd => 'Tap to add your backup files';

  @override
  String get clickToAdd => 'Click to add your backup files';

  @override
  String get jwlibraryFiles => '.jwlibrary files';

  @override
  String get addTwoToStart => 'Add two or more backups to get started.';

  @override
  String get newest => 'Newest';

  @override
  String get remove => 'Remove';

  @override
  String mergeAddMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $countString more to merge',
      one: 'Add 1 more to merge',
    );
    return '$_temp0';
  }

  @override
  String mergeBackups(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Merge $countString backups';
  }

  @override
  String get merging => 'Merging your backups...';

  @override
  String get fewSeconds => 'This usually takes a few seconds.';

  @override
  String get cancel => 'Cancel';

  @override
  String get stageStarting => 'Starting...';

  @override
  String stageReading(String file) {
    return 'Reading $file';
  }

  @override
  String stageMerging(String file) {
    return 'Adding $file';
  }

  @override
  String get stageChecking => 'Checking the result...';

  @override
  String get stagePacking => 'Making your new backup...';

  @override
  String get readyTitle => 'Your merged backup is ready!';

  @override
  String get combined =>
      'Your older backups are now combined with your newest one.';

  @override
  String get nothingNew => 'Your newest backup already had everything.';

  @override
  String itHolds(String notes, String highlights) {
    return 'It holds $notes and $highlights.';
  }

  @override
  String noteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString notes',
      one: '1 note',
    );
    return '$_temp0';
  }

  @override
  String highlightCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString highlights',
      one: '1 highlight',
    );
    return '$_temp0';
  }

  @override
  String get damagedTitle => 'This merged backup can\'t be used';

  @override
  String get damagedText =>
      'The new file didn\'t pass its final check, so it can\'t be saved. Your original backups were not changed. Try again, or use other backup files.';

  @override
  String get catNotes => 'Notes';

  @override
  String get catHighlights => 'Highlights';

  @override
  String get catBookmarks => 'Bookmarks';

  @override
  String get catAnswers => 'Typed answers';

  @override
  String get catTags => 'Tags';

  @override
  String get catTagged => 'Items with a tag';

  @override
  String get catPlaylists => 'Playlists';

  @override
  String get catPlaylistItems => 'Playlist items';

  @override
  String get catMedia => 'Photos and other files';

  @override
  String added(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString added';
  }

  @override
  String updated(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString updated';
  }

  @override
  String get goodToKnow => 'Good to know';

  @override
  String noticeNotesDiffer(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString notes were different in your backups. The newest version was kept.',
      one: '1 note was different in your backups. The newest version was kept.',
    );
    return '$_temp0';
  }

  @override
  String noticeAnswersDiffer(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString typed answers were different. The ones in your newer backup were kept.',
      one: '1 typed answer was different. The one in your newer backup was kept.',
    );
    return '$_temp0';
  }

  @override
  String noticeHighlightsCombined(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString highlights were on the same words twice. They are now one each, in the color from your newer backup.',
      one: '1 highlight was on the same words twice. It is now one, in the color from your newer backup.',
    );
    return '$_temp0';
  }

  @override
  String noticeBookmarksFull(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString bookmarks did not fit. JW Library has room for 10 in each publication.',
      one: '1 bookmark did not fit. JW Library has room for 10 in each publication.',
    );
    return '$_temp0';
  }

  @override
  String noticeHighlightsSkipped(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString highlights could not be added, because their place was not found.',
      one: '1 highlight could not be added, because its place was not found.',
    );
    return '$_temp0';
  }

  @override
  String noticeNotesDetached(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString notes were kept, but without the highlight or place they belonged to.',
      one:
          '1 note was kept, but without the highlight or place it belonged to.',
    );
    return '$_temp0';
  }

  @override
  String noticePlaylistsSkipped(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The playlists in $countString older backups could not be added.',
      one: 'The playlists in 1 older backup could not be added.',
    );
    return '$_temp0';
  }

  @override
  String noticeMediaMissing(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString photos or other files were missing from every backup.',
      one: '1 photo or other file was missing from every backup.',
    );
    return '$_temp0';
  }

  @override
  String get noticeDataLeftOut =>
      'Some information could not be added, because your newest backup has no place for it. The details say which.';

  @override
  String get showDetails => 'Show details';

  @override
  String get hideDetails => 'Hide details';

  @override
  String get chooseWhereToSave => 'Choose where to save it';

  @override
  String get saveFailed =>
      'It wasn\'t saved. Your merged backup is still here: check that there is free space, or choose another folder, and try again.';

  @override
  String savedAs(String name) {
    return 'Saved as $name';
  }

  @override
  String get savedOnDevice => 'Saved to your device.';

  @override
  String savedTo(String path) {
    return 'Saved to:\n$path';
  }

  @override
  String get startNewMerge => 'Start a new merge';

  @override
  String get nextTitle => 'What to do next';

  @override
  String get next1 => 'Open *JW Library* on this device.';

  @override
  String get next2 => 'Choose *Personal Study*, then *Backup and Restore*.';

  @override
  String get next3 =>
      'Choose *Restore a Backup* and pick the file you just saved.';

  @override
  String get next4 =>
      'Send the same file to your other devices and restore it there too. Then they all match.';

  @override
  String get nextWarning =>
      'Restoring replaces what is in JW Library now. If you added anything since you made your backups, make a new backup and merge again first.';

  @override
  String get sendToDevice => 'Send to another device';

  @override
  String get shareFailed =>
      'Sharing didn\'t open. Your backup is still saved on this device.';

  @override
  String get showInFolder => 'Show the file in its folder';

  @override
  String get wentWrong => 'Something went wrong';

  @override
  String get originalsSafe => 'Your original backup files were not changed.';

  @override
  String get tryAgain => 'Try again';

  @override
  String errorBadBackup(String file) {
    return '\"$file\" isn\'t a JW Library backup, or it is damaged. Remove it and try again.';
  }

  @override
  String errorNewer(String file) {
    return '\"$file\" comes from a newer version of JW Library than this version of JW Fusion supports. The merge was stopped so that nothing gets lost. A JW Fusion update that supports it is coming. Keep your backups, update JW Fusion when it is available, then merge again.';
  }

  @override
  String get errorMerge =>
      'Your backups could not be merged. Please try again.';

  @override
  String get errorGone =>
      'The merged file is no longer available. Please merge again.';

  @override
  String skippedType(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString files were skipped. Only .jwlibrary backups work here.',
      one: '1 file was skipped. Only .jwlibrary backups work here.',
    );
    return '$_temp0';
  }

  @override
  String skippedSame(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Skipped $countString files, because they are the same as ones in your list.',
      one: 'Skipped 1 file, because it is the same as one in your list.',
    );
    return '$_temp0';
  }

  @override
  String skippedInvalid(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString files weren\'t added. They don\'t look like JW Library backups.',
      one: '1 file wasn\'t added. It doesn\'t look like a JW Library backup.',
    );
    return '$_temp0';
  }

  @override
  String get receivedBusy =>
      'Finish or save this merge first, then share the backup again.';

  @override
  String get findLink => 'Can\'t find your backup?';

  @override
  String get findTitle => 'Find your backup';

  @override
  String get findEnding => 'Backup file names end in .jwlibrary.';

  @override
  String get findMobile1 =>
      'Close this and tap the button to add or select a backup. Your files open.';

  @override
  String get findMobile2 =>
      'Tap the *magnifying glass* near the top and type *jwlibrary*.';

  @override
  String get findMobile3 =>
      'Nothing there? Tap the *three lines* in the top corner to look somewhere else, such as *Downloads* or your phone\'s name.';

  @override
  String get findPc1 =>
      'Close this and click the button to add or select a backup. Your files open.';

  @override
  String get findPc2 => 'Choose *Downloads* on the left side.';

  @override
  String get findPc3 =>
      'Nothing there? Choose *This PC* on the left, then type *jwlibrary* in the search box at the top right. This can take a few minutes.';

  @override
  String get findStill => 'Still not there?';

  @override
  String get findStill1 =>
      'Open JW Library and choose *Personal Study*, then *Backup and Restore*, then *Create a Backup*. Save it in Downloads.';

  @override
  String get findStill2 =>
      'Is the backup on another device? Send it to this one first. Emailing it to yourself is an easy way.';

  @override
  String get ok => 'OK';

  @override
  String updateReady(String version) {
    return 'JW Fusion $version is ready to download. It is free, and your backups stay as they are.';
  }

  @override
  String get updateOpening =>
      'The download is opening in your web browser. When it finishes, open the downloaded file and follow the steps.\n\nIf Windows says \"Windows protected your PC\", choose \"More info\", then \"Run anyway\".';

  @override
  String get updateNoBrowser =>
      'Your web browser did not open. To get the update, open your browser and go to jwfusion.org.';

  @override
  String get updateAvailable => 'Update available';

  @override
  String get downloadUpdate => 'Download update';

  @override
  String get notNow => 'Not now';

  @override
  String get close => 'Close';

  @override
  String get checkUpdates => 'Check for updates';

  @override
  String get checkUpdatesHint => 'See if you have the latest version.';

  @override
  String get checking => 'Checking...';

  @override
  String get upToDate => 'You\'re on the latest version.';

  @override
  String get checkFailed =>
      'Couldn\'t check. Make sure you\'re connected to the internet, then try again.';

  @override
  String get checkPlay => 'Check on Google Play';

  @override
  String get checkPlayHint =>
      'If you see an Update button there, a newer version is ready.';

  @override
  String get playFailed =>
      'Google Play didn\'t open. Open the Play Store app and search for JW Fusion.';

  @override
  String version(String version) {
    return 'Version $version';
  }

  @override
  String buildCopy(String build) {
    return 'Build $build. Tap to copy.';
  }

  @override
  String get versionCopied => 'Version copied';

  @override
  String get appearance => 'Appearance';

  @override
  String get matchDevice => 'Match my device';

  @override
  String get light => 'Light';

  @override
  String get dark => 'Dark';

  @override
  String get language => 'Language';

  @override
  String get howItWorks => 'How it works';

  @override
  String get howItWorksHint => 'The three steps, and what is kept.';

  @override
  String get how1 =>
      '*Pick your backups.* Add two or more .jwlibrary files, from this device or another one.';

  @override
  String get how2 =>
      '*Merge them.* JW Fusion combines them into one new file. Your original files are never changed.';

  @override
  String get how3 =>
      '*Save the result.* Then restore it in JW Library, like any other backup.';

  @override
  String get howKept => 'What is kept';

  @override
  String get howKeptText =>
      'The notes, highlights, bookmarks, tags and playlists from all your backups are put together. If a note is different in two of them, the newest version is kept.\n\nSomething you deleted on one device comes back if another backup still has it.';

  @override
  String get legal =>
      'JW Fusion is an independent, unofficial tool and is not affiliated with or endorsed by the Watch Tower Bible and Tract Society of Pennsylvania. \"JW Library\" is their trademark. All merging happens on this device. Nothing is uploaded.';

  @override
  String get legalWindows =>
      'When it opens, and when you choose \"Check for updates\", JW Fusion asks jwfusion.org for the newest version. Nothing about you or your backups is sent.';

  @override
  String get exploreHeading => 'Browse a backup without merging it';

  @override
  String get exploreIntro =>
      'Open one backup to read, search and save its notes. Nothing is changed or uploaded.';

  @override
  String get chooseBackup => 'Choose a backup';

  @override
  String get readingBackup => 'Reading backup...';

  @override
  String get exploreWrongType => 'Please choose a .jwlibrary backup file.';

  @override
  String get exploreInvalid =>
      'That file doesn\'t look like a JW Library backup.';

  @override
  String get exploreGone =>
      'That file could not be opened. It may have moved or been deleted.';

  @override
  String get exploreUnreadable =>
      'That backup could not be read. Please try another file.';

  @override
  String get exploreEmpty => 'This backup has no notes in it.';

  @override
  String get changeFile => 'Change file';

  @override
  String get searchNotes => 'Search your notes';

  @override
  String get clearSearch => 'Clear search';

  @override
  String matchCount(int shown, String total) {
    final intl.NumberFormat shownNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String shownString = shownNumberFormat.format(shown);

    return '$shownString of $total match';
  }

  @override
  String get expandAll => 'Expand all';

  @override
  String get collapseAll => 'Collapse all';

  @override
  String get noMatches => 'No notes match your search.';

  @override
  String get noPlace => 'Notes without a place';

  @override
  String get showMore => 'Show more';

  @override
  String get showLess => 'Show less';

  @override
  String get exportHint =>
      'Save the notes shown above as a file. Search first to save only some of them.';

  @override
  String get exportMarkdown => 'Text (Markdown)';

  @override
  String get exportCsv => 'Spreadsheet (CSV)';

  @override
  String get exportJson => 'Data (JSON)';

  @override
  String get exportSaved => 'Your notes were saved.';

  @override
  String get exportFailed =>
      'The notes weren\'t saved. Check that there is free space, or choose another folder, and try again.';

  @override
  String get dialogPickMany => 'Choose your backup files';

  @override
  String get dialogSave => 'Save your merged backup';

  @override
  String get dialogSaveNotes => 'Save your notes';
}
