import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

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
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Samvahi'**
  String get appName;

  /// No description provided for @tagline.
  ///
  /// In en, this message translates to:
  /// **'We don\'t move your money. We help you manage it.'**
  String get tagline;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loading;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @removed.
  ///
  /// In en, this message translates to:
  /// **'Removed'**
  String get removed;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @undoFailed.
  ///
  /// In en, this message translates to:
  /// **'That couldn\'t be undone.'**
  String get undoFailed;

  /// No description provided for @justSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get justSaved;

  /// No description provided for @justDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get justDeleted;

  /// No description provided for @justRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed'**
  String get justRemoved;

  /// No description provided for @searchPeople.
  ///
  /// In en, this message translates to:
  /// **'Search people'**
  String get searchPeople;

  /// No description provided for @sortOpen.
  ///
  /// In en, this message translates to:
  /// **'Open first'**
  String get sortOpen;

  /// No description provided for @sortName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get sortName;

  /// No description provided for @sortAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get sortAmount;

  /// No description provided for @hideSettled.
  ///
  /// In en, this message translates to:
  /// **'Hide settled'**
  String get hideSettled;

  /// No description provided for @settledHidden.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 settled person hidden} other{{count} settled people hidden}}'**
  String settledHidden(int count);

  /// No description provided for @noPersonMatch.
  ///
  /// In en, this message translates to:
  /// **'No one matches'**
  String get noPersonMatch;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @correct.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get correct;

  /// No description provided for @corrected.
  ///
  /// In en, this message translates to:
  /// **'Edited'**
  String get corrected;

  /// No description provided for @replace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get replace;

  /// No description provided for @restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// No description provided for @goBack.
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get goBack;

  /// No description provided for @keepIt.
  ///
  /// In en, this message translates to:
  /// **'Keep it'**
  String get keepIt;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @continueLabel.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueLabel;

  /// No description provided for @moreOptions.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get moreOptions;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @people.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get people;

  /// No description provided for @groups.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get groups;

  /// No description provided for @activity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activity;

  /// No description provided for @history.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get history;

  /// No description provided for @you.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get you;

  /// No description provided for @now.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get now;

  /// No description provided for @after.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get after;

  /// No description provided for @date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get date;

  /// No description provided for @amount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get amount;

  /// No description provided for @amountHidden.
  ///
  /// In en, this message translates to:
  /// **'Amount hidden'**
  String get amountHidden;

  /// No description provided for @amountKeep.
  ///
  /// In en, this message translates to:
  /// **'The amount is hidden. Leave this empty to keep it, or type a new one.'**
  String get amountKeep;

  /// No description provided for @hideAmounts.
  ///
  /// In en, this message translates to:
  /// **'Hide amounts'**
  String get hideAmounts;

  /// No description provided for @showAmounts.
  ///
  /// In en, this message translates to:
  /// **'Show amounts'**
  String get showAmounts;

  /// No description provided for @labelPrivate.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get labelPrivate;

  /// No description provided for @labelLocal.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get labelLocal;

  /// No description provided for @labelMine.
  ///
  /// In en, this message translates to:
  /// **'Recorded by you'**
  String get labelMine;

  /// No description provided for @labelDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get labelDeleted;

  /// No description provided for @notYet.
  ///
  /// In en, this message translates to:
  /// **'Not in this version'**
  String get notYet;

  /// No description provided for @cantShow.
  ///
  /// In en, this message translates to:
  /// **'This can\'t be shown'**
  String get cantShow;

  /// No description provided for @cantShowBody.
  ///
  /// In en, this message translates to:
  /// **'Your records haven\'t changed. Close the app and open it again.'**
  String get cantShowBody;

  /// No description provided for @notHere.
  ///
  /// In en, this message translates to:
  /// **'Not here any more'**
  String get notHere;

  /// No description provided for @notHereBody.
  ///
  /// In en, this message translates to:
  /// **'This entry was deleted for good, or belongs to a group you deleted.'**
  String get notHereBody;

  /// No description provided for @notSaved.
  ///
  /// In en, this message translates to:
  /// **'Not saved'**
  String get notSaved;

  /// No description provided for @upTo.
  ///
  /// In en, this message translates to:
  /// **'Up to {limit}'**
  String upTo(String limit);

  /// No description provided for @errAmountInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount in rupees, such as 2,000 or 125.75.'**
  String get errAmountInvalid;

  /// No description provided for @errAmountSmall.
  ///
  /// In en, this message translates to:
  /// **'The amount must be more than zero.'**
  String get errAmountSmall;

  /// No description provided for @errAmountLarge.
  ///
  /// In en, this message translates to:
  /// **'One entry can be at most {limit}.'**
  String errAmountLarge(String limit);

  /// No description provided for @errTotalLarge.
  ///
  /// In en, this message translates to:
  /// **'The total would be larger than the app can hold.'**
  String get errTotalLarge;

  /// No description provided for @errNothingOwed.
  ///
  /// In en, this message translates to:
  /// **'Nothing is owed in this direction, so there\'s nothing to record.'**
  String get errNothingOwed;

  /// No description provided for @errMoreThanOwed.
  ///
  /// In en, this message translates to:
  /// **'That\'s more than is still owed. The most you can record is {limit}.'**
  String errMoreThanOwed(String limit);

  /// No description provided for @errBelowRepaid.
  ///
  /// In en, this message translates to:
  /// **'The amount can\'t be less than what was already paid back, {limit}. Edit or remove a repayment first.'**
  String errBelowRepaid(String limit);

  /// No description provided for @errSplitSmall.
  ///
  /// In en, this message translates to:
  /// **'This amount is too small to split between so many people.'**
  String get errSplitSmall;

  /// No description provided for @errFutureDate.
  ///
  /// In en, this message translates to:
  /// **'Choose today or an earlier date.'**
  String get errFutureDate;

  /// No description provided for @errDueBefore.
  ///
  /// In en, this message translates to:
  /// **'The due date can\'t be before the date of the entry.'**
  String get errDueBefore;

  /// No description provided for @errRequired.
  ///
  /// In en, this message translates to:
  /// **'Fill this in.'**
  String get errRequired;

  /// No description provided for @errTooLong.
  ///
  /// In en, this message translates to:
  /// **'This is too long.'**
  String get errTooLong;

  /// No description provided for @errChoosePeople.
  ///
  /// In en, this message translates to:
  /// **'Choose at least one person.'**
  String get errChoosePeople;

  /// No description provided for @errSamePerson.
  ///
  /// In en, this message translates to:
  /// **'Choose two different people.'**
  String get errSamePerson;

  /// No description provided for @errDuplicateName.
  ///
  /// In en, this message translates to:
  /// **'That name is already in this group. Add something to tell them apart.'**
  String get errDuplicateName;

  /// No description provided for @errOutdated.
  ///
  /// In en, this message translates to:
  /// **'This entry changed after you opened it. Go back and open it again.'**
  String get errOutdated;

  /// No description provided for @errNotFound.
  ///
  /// In en, this message translates to:
  /// **'This entry can\'t be changed any more. Go back and check it.'**
  String get errNotFound;

  /// No description provided for @errStorage.
  ///
  /// In en, this message translates to:
  /// **'This couldn\'t be saved. Nothing was changed.'**
  String get errStorage;

  /// No description provided for @continueGuest.
  ///
  /// In en, this message translates to:
  /// **'Continue as guest'**
  String get continueGuest;

  /// No description provided for @welcomeChoice.
  ///
  /// In en, this message translates to:
  /// **'Signing in shares your name, email and picture with Google and our server, and saves your records online; you confirm you are 18 or over. Guest records stay on this phone.'**
  String get welcomeChoice;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Know what\'s yours, what\'s theirs, and what\'s still open.'**
  String get welcomeTitle;

  /// No description provided for @welcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Keep track of money between you and people you know. This app never moves money.'**
  String get welcomeBody;

  /// No description provided for @privateByDefault.
  ///
  /// In en, this message translates to:
  /// **'Private by default'**
  String get privateByDefault;

  /// No description provided for @privateByDefaultBody.
  ///
  /// In en, this message translates to:
  /// **'Kept on your phone.'**
  String get privateByDefaultBody;

  /// No description provided for @worksOffline.
  ///
  /// In en, this message translates to:
  /// **'Works offline'**
  String get worksOffline;

  /// No description provided for @worksOfflineBody.
  ///
  /// In en, this message translates to:
  /// **'No account needed.'**
  String get worksOfflineBody;

  /// No description provided for @getStarted.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get getStarted;

  /// No description provided for @ageTitle.
  ///
  /// In en, this message translates to:
  /// **'Before you start'**
  String get ageTitle;

  /// No description provided for @ageBody.
  ///
  /// In en, this message translates to:
  /// **'This app is for people aged 18 or over.'**
  String get ageBody;

  /// No description provided for @ageNote.
  ///
  /// In en, this message translates to:
  /// **'We don\'t ask for your date of birth. Your answer is saved only on this phone.'**
  String get ageNote;

  /// No description provided for @over18.
  ///
  /// In en, this message translates to:
  /// **'I\'m 18 or over'**
  String get over18;

  /// No description provided for @under18.
  ///
  /// In en, this message translates to:
  /// **'I\'m under 18'**
  String get under18;

  /// No description provided for @under18Title.
  ///
  /// In en, this message translates to:
  /// **'This app is for adults'**
  String get under18Title;

  /// No description provided for @under18Body.
  ///
  /// In en, this message translates to:
  /// **'You can\'t use it yet. Nothing about you was saved.'**
  String get under18Body;

  /// No description provided for @closeApp.
  ///
  /// In en, this message translates to:
  /// **'Close the app'**
  String get closeApp;

  /// No description provided for @whereTitle.
  ///
  /// In en, this message translates to:
  /// **'Where your records live'**
  String get whereTitle;

  /// No description provided for @wherePrivate.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get wherePrivate;

  /// No description provided for @wherePrivateBody.
  ///
  /// In en, this message translates to:
  /// **'Money you lent or borrowed. Saved online for your account when signed in; others see it only if you have linked them.'**
  String get wherePrivateBody;

  /// No description provided for @whereLocal.
  ///
  /// In en, this message translates to:
  /// **'Local groups'**
  String get whereLocal;

  /// No description provided for @whereLocalBody.
  ///
  /// In en, this message translates to:
  /// **'Groups you track by yourself. Saved online for your account when signed in; nobody else sees them.'**
  String get whereLocalBody;

  /// No description provided for @whereShared.
  ///
  /// In en, this message translates to:
  /// **'Shared'**
  String get whereShared;

  /// No description provided for @whereSharedBody.
  ///
  /// In en, this message translates to:
  /// **'Records you agree on with others. This comes in a later version.'**
  String get whereSharedBody;

  /// No description provided for @whereSharedNow.
  ///
  /// In en, this message translates to:
  /// **'Records you agree on with others. They need a Google sign-in.'**
  String get whereSharedNow;

  /// No description provided for @onlyCopy.
  ///
  /// In en, this message translates to:
  /// **'Your phone holds the only copy'**
  String get onlyCopy;

  /// No description provided for @onlyCopyBody.
  ///
  /// In en, this message translates to:
  /// **'Make a backup, because we can\'t recover your records if the phone is lost.'**
  String get onlyCopyBody;

  /// No description provided for @whoCanOpen.
  ///
  /// In en, this message translates to:
  /// **'Anyone who can open this app on this phone can see your records. You can add an app lock next.'**
  String get whoCanOpen;

  /// No description provided for @lockSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Lock the app?'**
  String get lockSetupTitle;

  /// No description provided for @lockSetupHead.
  ///
  /// In en, this message translates to:
  /// **'Ask before opening'**
  String get lockSetupHead;

  /// No description provided for @lockSetupBody.
  ///
  /// In en, this message translates to:
  /// **'Use your fingerprint, face or phone PIN when you open the app.'**
  String get lockSetupBody;

  /// No description provided for @lockLimit.
  ///
  /// In en, this message translates to:
  /// **'The lock controls who can open the screens. It can\'t protect a phone that has been taken over by harmful software.'**
  String get lockLimit;

  /// No description provided for @turnOn.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get turnOn;

  /// No description provided for @notNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// No description provided for @noScreenLock.
  ///
  /// In en, this message translates to:
  /// **'Set a screen lock in your phone\'s settings first.'**
  String get noScreenLock;

  /// No description provided for @unlockReason.
  ///
  /// In en, this message translates to:
  /// **'Unlock your records'**
  String get unlockReason;

  /// No description provided for @unlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// No description provided for @lockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock to continue'**
  String get lockedTitle;

  /// No description provided for @lockedBody.
  ///
  /// In en, this message translates to:
  /// **'Use your fingerprint, face or phone PIN.'**
  String get lockedBody;

  /// No description provided for @stoppedTitle.
  ///
  /// In en, this message translates to:
  /// **'The app has stopped'**
  String get stoppedTitle;

  /// No description provided for @noEncryption.
  ///
  /// In en, this message translates to:
  /// **'Encryption isn\'t available'**
  String get noEncryption;

  /// No description provided for @noEncryptionBody.
  ///
  /// In en, this message translates to:
  /// **'To protect your records, the app won\'t open them without it. Nothing was changed.'**
  String get noEncryptionBody;

  /// No description provided for @stoppedHelp.
  ///
  /// In en, this message translates to:
  /// **'Install the latest version from the place you got the app, then open it again. Don\'t uninstall it first, because that would erase records on this phone.'**
  String get stoppedHelp;

  /// No description provided for @recoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'We can\'t open your records'**
  String get recoveryTitle;

  /// No description provided for @nothingDeleted.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been deleted'**
  String get nothingDeleted;

  /// No description provided for @recoveryKey.
  ///
  /// In en, this message translates to:
  /// **'The key that unlocks this file is missing. The file is still on your phone.'**
  String get recoveryKey;

  /// No description provided for @recoveryStorage.
  ///
  /// In en, this message translates to:
  /// **'Your phone\'s key storage didn\'t answer. This can be temporary. The file is still on your phone.'**
  String get recoveryStorage;

  /// No description provided for @recoveryMissing.
  ///
  /// In en, this message translates to:
  /// **'The app can\'t find the file with your records. The app hasn\'t removed it.'**
  String get recoveryMissing;

  /// No description provided for @recoveryDamaged.
  ///
  /// In en, this message translates to:
  /// **'The file with your records is damaged. It\'s still on your phone.'**
  String get recoveryDamaged;

  /// No description provided for @recoveryKeyInvalid.
  ///
  /// In en, this message translates to:
  /// **'What\'s stored as the key for this file can\'t be a key. The file is still on your phone.'**
  String get recoveryKeyInvalid;

  /// No description provided for @recoveryUnreadable.
  ///
  /// In en, this message translates to:
  /// **'The key on this phone doesn\'t open the file. Either the key is wrong or the file is damaged. We can\'t tell which. The file is still on your phone.'**
  String get recoveryUnreadable;

  /// No description provided for @recoveryBusy.
  ///
  /// In en, this message translates to:
  /// **'The file with your records is in use. Wait a moment, then try again. Nothing is lost.'**
  String get recoveryBusy;

  /// No description provided for @recoveryFull.
  ///
  /// In en, this message translates to:
  /// **'Your phone\'s storage is full. Free up some space, then try again. The file is still on your phone.'**
  String get recoveryFull;

  /// No description provided for @recoveryAccess.
  ///
  /// In en, this message translates to:
  /// **'Android didn\'t let the app open the file. Restart your phone, then try again. The file is still on your phone.'**
  String get recoveryAccess;

  /// No description provided for @recoveryIo.
  ///
  /// In en, this message translates to:
  /// **'Your phone couldn\'t read or write the file. This can be temporary. Restart your phone, then try again.'**
  String get recoveryIo;

  /// No description provided for @recoveryUnknown.
  ///
  /// In en, this message translates to:
  /// **'Something stopped the app from opening your records, and we can\'t tell what. The app hasn\'t removed anything. Try again first.'**
  String get recoveryUnknown;

  /// No description provided for @recoveryNewer.
  ///
  /// In en, this message translates to:
  /// **'These records were made by a newer version of the app. Install the latest version to open them.'**
  String get recoveryNewer;

  /// No description provided for @whatYouCanDo.
  ///
  /// In en, this message translates to:
  /// **'What you can do'**
  String get whatYouCanDo;

  /// No description provided for @tryAgainBody.
  ///
  /// In en, this message translates to:
  /// **'Sometimes this is temporary, for example after a phone update.'**
  String get tryAgainBody;

  /// No description provided for @restoreBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore a backup'**
  String get restoreBackup;

  /// No description provided for @restoreNeeds.
  ///
  /// In en, this message translates to:
  /// **'You need the backup file and its passphrase.'**
  String get restoreNeeds;

  /// No description provided for @startEmpty.
  ///
  /// In en, this message translates to:
  /// **'Start with an empty record'**
  String get startEmpty;

  /// No description provided for @startEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'The locked file is kept. You confirm first.'**
  String get startEmptyBody;

  /// No description provided for @startEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Start with an empty record?'**
  String get startEmptyTitle;

  /// No description provided for @startEmptyAsk.
  ///
  /// In en, this message translates to:
  /// **'You\'ll see no records. The current file stays on this phone, but the app can\'t open it now.'**
  String get startEmptyAsk;

  /// No description provided for @startEmptyYes.
  ///
  /// In en, this message translates to:
  /// **'Start empty'**
  String get startEmptyYes;

  /// No description provided for @recoveryNote.
  ///
  /// In en, this message translates to:
  /// **'We don\'t have a copy of your records or your key.'**
  String get recoveryNote;

  /// No description provided for @homeEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get homeEmpty;

  /// No description provided for @homeEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Start with something you remember: money you lent, borrowed, or split.'**
  String get homeEmptyBody;

  /// No description provided for @addDebt.
  ///
  /// In en, this message translates to:
  /// **'Add money lent or borrowed'**
  String get addDebt;

  /// No description provided for @addDebtBody.
  ///
  /// In en, this message translates to:
  /// **'Private, on this phone'**
  String get addDebtBody;

  /// No description provided for @splitBill.
  ///
  /// In en, this message translates to:
  /// **'Split a bill'**
  String get splitBill;

  /// No description provided for @splitBillBody.
  ///
  /// In en, this message translates to:
  /// **'With a group that only you keep'**
  String get splitBillBody;

  /// No description provided for @moneyWithOthers.
  ///
  /// In en, this message translates to:
  /// **'Your money with others'**
  String get moneyWithOthers;

  /// No description provided for @comesToYou.
  ///
  /// In en, this message translates to:
  /// **'Comes to you'**
  String get comesToYou;

  /// No description provided for @goesFromYou.
  ///
  /// In en, this message translates to:
  /// **'Goes from you'**
  String get goesFromYou;

  /// No description provided for @comingUp.
  ///
  /// In en, this message translates to:
  /// **'Coming up'**
  String get comingUp;

  /// No description provided for @recent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get recent;

  /// No description provided for @seeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get seeAll;

  /// No description provided for @backupDue.
  ///
  /// In en, this message translates to:
  /// **'Your backup is getting old'**
  String get backupDue;

  /// No description provided for @backupDueBody.
  ///
  /// In en, this message translates to:
  /// **'You\'ve changed records since then. If you lose this phone, those changes are gone.'**
  String get backupDueBody;

  /// No description provided for @youLent.
  ///
  /// In en, this message translates to:
  /// **'You lent'**
  String get youLent;

  /// No description provided for @youBorrowed.
  ///
  /// In en, this message translates to:
  /// **'You borrowed'**
  String get youBorrowed;

  /// No description provided for @groupsOweYou.
  ///
  /// In en, this message translates to:
  /// **'Groups owe you'**
  String get groupsOweYou;

  /// No description provided for @youOweGroups.
  ///
  /// In en, this message translates to:
  /// **'You owe groups'**
  String get youOweGroups;

  /// No description provided for @stillComing.
  ///
  /// In en, this message translates to:
  /// **'Still to come back to you'**
  String get stillComing;

  /// No description provided for @stillGoing.
  ///
  /// In en, this message translates to:
  /// **'Still to be paid by you'**
  String get stillGoing;

  /// No description provided for @onlyUnpaid.
  ///
  /// In en, this message translates to:
  /// **'Only what is still unpaid is counted.'**
  String get onlyUnpaid;

  /// No description provided for @onePerGroup.
  ///
  /// In en, this message translates to:
  /// **'Each group counts once, with your balance in it.'**
  String get onePerGroup;

  /// No description provided for @nothingOpen.
  ///
  /// In en, this message translates to:
  /// **'Nothing is open here.'**
  String get nothingOpen;

  /// No description provided for @whatHappened.
  ///
  /// In en, this message translates to:
  /// **'What happened?'**
  String get whatHappened;

  /// No description provided for @addLent.
  ///
  /// In en, this message translates to:
  /// **'I lent or borrowed money'**
  String get addLent;

  /// No description provided for @onlyISee.
  ///
  /// In en, this message translates to:
  /// **'Only I will see this'**
  String get onlyISee;

  /// No description provided for @addBill.
  ///
  /// In en, this message translates to:
  /// **'A group bill'**
  String get addBill;

  /// No description provided for @addBillBody.
  ///
  /// In en, this message translates to:
  /// **'Pick the group, then who paid'**
  String get addBillBody;

  /// No description provided for @whichGroup.
  ///
  /// In en, this message translates to:
  /// **'Which group?'**
  String get whichGroup;

  /// No description provided for @privateHeading.
  ///
  /// In en, this message translates to:
  /// **'Private, only you see it'**
  String get privateHeading;

  /// No description provided for @settledHeading.
  ///
  /// In en, this message translates to:
  /// **'Settled'**
  String get settledHeading;

  /// No description provided for @peopleEmpty.
  ///
  /// In en, this message translates to:
  /// **'No one here yet'**
  String get peopleEmpty;

  /// No description provided for @peopleEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Add money you lent or borrowed. The other person isn\'t told.'**
  String get peopleEmptyBody;

  /// No description provided for @peopleNote.
  ///
  /// In en, this message translates to:
  /// **'A name here and the same name in a group are separate records. They\'re never combined.'**
  String get peopleNote;

  /// No description provided for @deletedEntries.
  ///
  /// In en, this message translates to:
  /// **'Deleted entries'**
  String get deletedEntries;

  /// No description provided for @canBringBack.
  ///
  /// In en, this message translates to:
  /// **'{count} can be brought back'**
  String canBringBack(int count);

  /// No description provided for @paidBackFully.
  ///
  /// In en, this message translates to:
  /// **'All paid back'**
  String get paidBackFully;

  /// No description provided for @dueOn.
  ///
  /// In en, this message translates to:
  /// **'Due {day}'**
  String dueOn(String day);

  /// No description provided for @wasDue.
  ///
  /// In en, this message translates to:
  /// **'Was due {day}'**
  String wasDue(String day);

  /// No description provided for @toYou.
  ///
  /// In en, this message translates to:
  /// **'to you'**
  String get toYou;

  /// No description provided for @fromYou.
  ///
  /// In en, this message translates to:
  /// **'from you'**
  String get fromYou;

  /// No description provided for @settled.
  ///
  /// In en, this message translates to:
  /// **'Settled'**
  String get settled;

  /// No description provided for @lentOrBorrowed.
  ///
  /// In en, this message translates to:
  /// **'Lent or borrowed'**
  String get lentOrBorrowed;

  /// No description provided for @editEntry.
  ///
  /// In en, this message translates to:
  /// **'Edit entry'**
  String get editEntry;

  /// No description provided for @nobodyTold.
  ///
  /// In en, this message translates to:
  /// **'Private. Nobody is told.'**
  String get nobodyTold;

  /// No description provided for @iSent.
  ///
  /// In en, this message translates to:
  /// **'I sent'**
  String get iSent;

  /// No description provided for @iReceived.
  ///
  /// In en, this message translates to:
  /// **'I received'**
  String get iReceived;

  /// No description provided for @who.
  ///
  /// In en, this message translates to:
  /// **'Who'**
  String get who;

  /// No description provided for @whoHelp.
  ///
  /// In en, this message translates to:
  /// **'A name or nickname only you will see'**
  String get whoHelp;

  /// No description provided for @dueOptional.
  ///
  /// In en, this message translates to:
  /// **'Due date (optional)'**
  String get dueOptional;

  /// No description provided for @noteOptional.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get noteOptional;

  /// No description provided for @duplicateTitle.
  ///
  /// In en, this message translates to:
  /// **'Is this the same money?'**
  String get duplicateTitle;

  /// No description provided for @duplicateBody.
  ///
  /// In en, this message translates to:
  /// **'You already have a similar entry:'**
  String get duplicateBody;

  /// No description provided for @duplicateWhy.
  ///
  /// In en, this message translates to:
  /// **'Same amount, same name, and at most three days apart. This check happens only on your phone.'**
  String get duplicateWhy;

  /// No description provided for @saveAnyway.
  ///
  /// In en, this message translates to:
  /// **'Save anyway'**
  String get saveAnyway;

  /// No description provided for @lentOn.
  ///
  /// In en, this message translates to:
  /// **'I sent on {day}'**
  String lentOn(String day);

  /// No description provided for @borrowedOn.
  ///
  /// In en, this message translates to:
  /// **'I received on {day}'**
  String borrowedOn(String day);

  /// No description provided for @stillOwesYou.
  ///
  /// In en, this message translates to:
  /// **'{name} still owes you'**
  String stillOwesYou(String name);

  /// No description provided for @youStillOwe.
  ///
  /// In en, this message translates to:
  /// **'You still owe {name}'**
  String youStillOwe(String name);

  /// No description provided for @allPaidBack.
  ///
  /// In en, this message translates to:
  /// **'Everything was paid back'**
  String get allPaidBack;

  /// No description provided for @paidBack.
  ///
  /// In en, this message translates to:
  /// **'Paid back'**
  String get paidBack;

  /// No description provided for @stillToCome.
  ///
  /// In en, this message translates to:
  /// **'Still to come'**
  String get stillToCome;

  /// No description provided for @stillToPay.
  ///
  /// In en, this message translates to:
  /// **'Still to pay'**
  String get stillToPay;

  /// No description provided for @onlyYouRecorded.
  ///
  /// In en, this message translates to:
  /// **'Only you recorded this. {name} hasn\'t seen or confirmed it.'**
  String onlyYouRecorded(String name);

  /// No description provided for @recordRepayment.
  ///
  /// In en, this message translates to:
  /// **'Record repayment'**
  String get recordRepayment;

  /// No description provided for @noDueDate.
  ///
  /// In en, this message translates to:
  /// **'No due date'**
  String get noDueDate;

  /// No description provided for @noReminder.
  ///
  /// In en, this message translates to:
  /// **'No reminder. Tap to add one'**
  String get noReminder;

  /// No description provided for @reminderOn.
  ///
  /// In en, this message translates to:
  /// **'Reminder on {day}, {time}'**
  String reminderOn(String day, String time);

  /// No description provided for @paidYouBack.
  ///
  /// In en, this message translates to:
  /// **'{name} paid you back'**
  String paidYouBack(String name);

  /// No description provided for @youPaidBack.
  ///
  /// In en, this message translates to:
  /// **'You paid {name} back'**
  String youPaidBack(String name);

  /// No description provided for @youLentTo.
  ///
  /// In en, this message translates to:
  /// **'You sent to {name}'**
  String youLentTo(String name);

  /// No description provided for @youBorrowedFrom.
  ///
  /// In en, this message translates to:
  /// **'You received from {name}'**
  String youBorrowedFrom(String name);

  /// No description provided for @repaymentRemoved.
  ///
  /// In en, this message translates to:
  /// **'Repayment removed'**
  String get repaymentRemoved;

  /// No description provided for @wasCorrected.
  ///
  /// In en, this message translates to:
  /// **'Edited'**
  String get wasCorrected;

  /// No description provided for @stepDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get stepDeleted;

  /// No description provided for @stepBroughtBack.
  ///
  /// In en, this message translates to:
  /// **'Brought back'**
  String get stepBroughtBack;

  /// No description provided for @stepEdited.
  ///
  /// In en, this message translates to:
  /// **'Edited'**
  String get stepEdited;

  /// No description provided for @stepRepaymentEdited.
  ///
  /// In en, this message translates to:
  /// **'Repayment edited'**
  String get stepRepaymentEdited;

  /// No description provided for @stepRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed'**
  String get stepRemoved;

  /// No description provided for @stepAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get stepAdded;

  /// No description provided for @before.
  ///
  /// In en, this message translates to:
  /// **'Before: {what}'**
  String before(String what);

  /// No description provided for @editBody.
  ///
  /// In en, this message translates to:
  /// **'Earlier versions stay in history'**
  String get editBody;

  /// No description provided for @changeReminder.
  ///
  /// In en, this message translates to:
  /// **'Change reminder'**
  String get changeReminder;

  /// No description provided for @deleteBody.
  ///
  /// In en, this message translates to:
  /// **'You can bring it back later'**
  String get deleteBody;

  /// No description provided for @deleteForever.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get deleteForever;

  /// No description provided for @cantUndo.
  ///
  /// In en, this message translates to:
  /// **'Can\'t be undone'**
  String get cantUndo;

  /// No description provided for @deleteAsk.
  ///
  /// In en, this message translates to:
  /// **'Delete this entry?'**
  String get deleteAsk;

  /// No description provided for @deleteAskBody.
  ///
  /// In en, this message translates to:
  /// **'It stops counting, and moves to \"Deleted entries\" in People. You can bring it back with its history.'**
  String get deleteAskBody;

  /// No description provided for @deleteAskNote.
  ///
  /// In en, this message translates to:
  /// **'To remove it completely, choose \"Delete permanently\" instead.'**
  String get deleteAskNote;

  /// No description provided for @foreverAsk.
  ///
  /// In en, this message translates to:
  /// **'Delete this for good?'**
  String get foreverAsk;

  /// No description provided for @foreverBody.
  ///
  /// In en, this message translates to:
  /// **'This removes the entry, its earlier versions and its reminder from this phone. You can\'t undo it.'**
  String get foreverBody;

  /// No description provided for @copiesRemain.
  ///
  /// In en, this message translates to:
  /// **'Copies may remain'**
  String get copiesRemain;

  /// No description provided for @copiesRemainBody.
  ///
  /// In en, this message translates to:
  /// **'Backups and safety backups you already made may still contain it.'**
  String get copiesRemainBody;

  /// No description provided for @deletedOn.
  ///
  /// In en, this message translates to:
  /// **'Deleted on {day}'**
  String deletedOn(String day);

  /// No description provided for @notCounted.
  ///
  /// In en, this message translates to:
  /// **'Not counted anywhere'**
  String get notCounted;

  /// No description provided for @deletedBody.
  ///
  /// In en, this message translates to:
  /// **'You deleted this entry. Its history is still on this phone until you delete it permanently.'**
  String get deletedBody;

  /// No description provided for @bringBack.
  ///
  /// In en, this message translates to:
  /// **'Bring it back'**
  String get bringBack;

  /// No description provided for @broughtBack.
  ///
  /// In en, this message translates to:
  /// **'Brought back'**
  String get broughtBack;

  /// No description provided for @nothingDeletedHere.
  ///
  /// In en, this message translates to:
  /// **'Nothing deleted'**
  String get nothingDeletedHere;

  /// No description provided for @deletedNote.
  ///
  /// In en, this message translates to:
  /// **'Deleted entries don\'t count in any amount. They stay on this phone until you bring them back or delete them permanently.'**
  String get deletedNote;

  /// No description provided for @fullAmount.
  ///
  /// In en, this message translates to:
  /// **'Everything was paid back'**
  String get fullAmount;

  /// No description provided for @editRepayment.
  ///
  /// In en, this message translates to:
  /// **'Edit a repayment'**
  String get editRepayment;

  /// No description provided for @removeRepayment.
  ///
  /// In en, this message translates to:
  /// **'Remove this repayment'**
  String get removeRepayment;

  /// No description provided for @removeRepaymentAsk.
  ///
  /// In en, this message translates to:
  /// **'Remove this repayment?'**
  String get removeRepaymentAsk;

  /// No description provided for @removeRepaymentBody.
  ///
  /// In en, this message translates to:
  /// **'The amount counts as owed again. The history shows that it was removed.'**
  String get removeRepaymentBody;

  /// No description provided for @remindMe.
  ///
  /// In en, this message translates to:
  /// **'Remind me'**
  String get remindMe;

  /// No description provided for @reminderDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get reminderDay;

  /// No description provided for @reminderTime.
  ///
  /// In en, this message translates to:
  /// **'Time. Android may show it a little later'**
  String get reminderTime;

  /// No description provided for @reminderPast.
  ///
  /// In en, this message translates to:
  /// **'Choose a time that hasn\'t passed.'**
  String get reminderPast;

  /// No description provided for @onLockScreen.
  ///
  /// In en, this message translates to:
  /// **'On your lock screen'**
  String get onLockScreen;

  /// No description provided for @onLockScreenBody.
  ///
  /// In en, this message translates to:
  /// **'\"{text}\" No name or amount is shown.'**
  String onLockScreenBody(String text);

  /// No description provided for @reminderText.
  ///
  /// In en, this message translates to:
  /// **'You have a reminder.'**
  String get reminderText;

  /// No description provided for @reminderChannel.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get reminderChannel;

  /// No description provided for @notNotified.
  ///
  /// In en, this message translates to:
  /// **'{name} isn\'t notified.'**
  String notNotified(String name);

  /// No description provided for @notificationsBlocked.
  ///
  /// In en, this message translates to:
  /// **'Reminder saved, but Android is blocking notifications.'**
  String get notificationsBlocked;

  /// No description provided for @groupsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No groups yet'**
  String get groupsEmpty;

  /// No description provided for @groupsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Split a trip, a meal or household bills. You keep the record for everyone.'**
  String get groupsEmptyBody;

  /// No description provided for @sharedLater.
  ///
  /// In en, this message translates to:
  /// **'Sign in to share a group with people you are linked with.'**
  String get sharedLater;

  /// No description provided for @sharedOnHome.
  ///
  /// In en, this message translates to:
  /// **'Add a linked person to a group and it shows in their app too.'**
  String get sharedOnHome;

  /// No description provided for @newGroup.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get newGroup;

  /// No description provided for @groupName.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get groupName;

  /// No description provided for @whoIsIn.
  ///
  /// In en, this message translates to:
  /// **'Who is in it?'**
  String get whoIsIn;

  /// No description provided for @youKeepIt.
  ///
  /// In en, this message translates to:
  /// **'You keep this record'**
  String get youKeepIt;

  /// No description provided for @personName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get personName;

  /// No description provided for @addName.
  ///
  /// In en, this message translates to:
  /// **'Add this name'**
  String get addName;

  /// No description provided for @removeName.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String removeName(String name);

  /// No description provided for @onlyMeLocal.
  ///
  /// In en, this message translates to:
  /// **'Only you keep this'**
  String get onlyMeLocal;

  /// No description provided for @onlyMeLocalBody.
  ///
  /// In en, this message translates to:
  /// **'It stays on this phone. The others aren\'t told, and can\'t see or confirm it.'**
  String get onlyMeLocalBody;

  /// No description provided for @localStaysLocal.
  ///
  /// In en, this message translates to:
  /// **'People you are linked with see the group in their app.'**
  String get localStaysLocal;

  /// No description provided for @keptByYou.
  ///
  /// In en, this message translates to:
  /// **'{count} people, kept by you'**
  String keptByYou(int count);

  /// No description provided for @onlyOnThisPhone.
  ///
  /// In en, this message translates to:
  /// **'Only you'**
  String get onlyOnThisPhone;

  /// No description provided for @everyoneSettled.
  ///
  /// In en, this message translates to:
  /// **'Everyone is settled'**
  String get everyoneSettled;

  /// No description provided for @youAreSettled.
  ///
  /// In en, this message translates to:
  /// **'You are settled'**
  String get youAreSettled;

  /// No description provided for @groupOwesYou.
  ///
  /// In en, this message translates to:
  /// **'The group owes you'**
  String get groupOwesYou;

  /// No description provided for @youOweGroup.
  ///
  /// In en, this message translates to:
  /// **'You owe the group'**
  String get youOweGroup;

  /// No description provided for @balances.
  ///
  /// In en, this message translates to:
  /// **'Balances'**
  String get balances;

  /// No description provided for @getsBack.
  ///
  /// In en, this message translates to:
  /// **'Gets back'**
  String get getsBack;

  /// No description provided for @owes.
  ///
  /// In en, this message translates to:
  /// **'Owes'**
  String get owes;

  /// No description provided for @noExpenses.
  ///
  /// In en, this message translates to:
  /// **'No expenses yet.'**
  String get noExpenses;

  /// No description provided for @localNote.
  ///
  /// In en, this message translates to:
  /// **'There are no approvals here. Nobody else can see this group or has confirmed it.'**
  String get localNote;

  /// No description provided for @addExpense.
  ///
  /// In en, this message translates to:
  /// **'Add expense'**
  String get addExpense;

  /// No description provided for @settleUp.
  ///
  /// In en, this message translates to:
  /// **'Settle up'**
  String get settleUp;

  /// No description provided for @addPerson.
  ///
  /// In en, this message translates to:
  /// **'Add a person'**
  String get addPerson;

  /// No description provided for @addPersonBody.
  ///
  /// In en, this message translates to:
  /// **'They\'re not part of earlier expenses'**
  String get addPersonBody;

  /// No description provided for @deleteGroupAsk.
  ///
  /// In en, this message translates to:
  /// **'Delete this group?'**
  String get deleteGroupAsk;

  /// No description provided for @deleteGroupBody.
  ///
  /// In en, this message translates to:
  /// **'It stops counting, and moves to \"Deleted entries\" in People. You can bring it back with its history.'**
  String get deleteGroupBody;

  /// No description provided for @foreverGroupAsk.
  ///
  /// In en, this message translates to:
  /// **'Delete this group for good?'**
  String get foreverGroupAsk;

  /// No description provided for @foreverGroupBody.
  ///
  /// In en, this message translates to:
  /// **'This removes the group, its expenses, payments and history from this phone. You can\'t undo it.'**
  String get foreverGroupBody;

  /// No description provided for @paidSplit.
  ///
  /// In en, this message translates to:
  /// **'{name} paid, split between {count}'**
  String paidSplit(String name, int count);

  /// No description provided for @expense.
  ///
  /// In en, this message translates to:
  /// **'Expense'**
  String get expense;

  /// No description provided for @aPayment.
  ///
  /// In en, this message translates to:
  /// **'A payment'**
  String get aPayment;

  /// No description provided for @youPaidName.
  ///
  /// In en, this message translates to:
  /// **'You paid {name}'**
  String youPaidName(String name);

  /// No description provided for @namePaidYou.
  ///
  /// In en, this message translates to:
  /// **'{name} paid you'**
  String namePaidYou(String name);

  /// No description provided for @namePaidName.
  ///
  /// In en, this message translates to:
  /// **'{from} paid {to}'**
  String namePaidName(String from, String to);

  /// No description provided for @youPaidThis.
  ///
  /// In en, this message translates to:
  /// **'You paid this'**
  String get youPaidThis;

  /// No description provided for @namePaidThis.
  ///
  /// In en, this message translates to:
  /// **'{name} paid this'**
  String namePaidThis(String name);

  /// No description provided for @whatFor.
  ///
  /// In en, this message translates to:
  /// **'What was it for?'**
  String get whatFor;

  /// No description provided for @whoPaid.
  ///
  /// In en, this message translates to:
  /// **'Who paid?'**
  String get whoPaid;

  /// No description provided for @splitBetween.
  ///
  /// In en, this message translates to:
  /// **'Split equally between'**
  String get splitBetween;

  /// No description provided for @notIncluded.
  ///
  /// In en, this message translates to:
  /// **'Not included'**
  String get notIncluded;

  /// No description provided for @leftoverNote.
  ///
  /// In en, this message translates to:
  /// **'Leftover paise go to the person who paid, then in the order people joined.'**
  String get leftoverNote;

  /// No description provided for @correctExpense.
  ///
  /// In en, this message translates to:
  /// **'Edit expense'**
  String get correctExpense;

  /// No description provided for @reviewChange.
  ///
  /// In en, this message translates to:
  /// **'Review change'**
  String get reviewChange;

  /// No description provided for @correctAsk.
  ///
  /// In en, this message translates to:
  /// **'Save this change?'**
  String get correctAsk;

  /// No description provided for @correctBody.
  ///
  /// In en, this message translates to:
  /// **'Payments already recorded stay as they are. These are the balances before and after.'**
  String get correctBody;

  /// No description provided for @saveChange.
  ///
  /// In en, this message translates to:
  /// **'Save change'**
  String get saveChange;

  /// No description provided for @shares.
  ///
  /// In en, this message translates to:
  /// **'Shares'**
  String get shares;

  /// No description provided for @people2.
  ///
  /// In en, this message translates to:
  /// **'split between {count}'**
  String people2(int count);

  /// No description provided for @removeExpenseAsk.
  ///
  /// In en, this message translates to:
  /// **'Remove this expense?'**
  String get removeExpenseAsk;

  /// No description provided for @removeExpenseBody.
  ///
  /// In en, this message translates to:
  /// **'It stays in the history but no longer counts. Payments stay as they are. These are the balances before and after.'**
  String get removeExpenseBody;

  /// No description provided for @settleIntro.
  ///
  /// In en, this message translates to:
  /// **'Ways to settle everyone\'s balance.'**
  String get settleIntro;

  /// No description provided for @nothingPaid.
  ///
  /// In en, this message translates to:
  /// **'Nothing here has been paid.'**
  String get nothingPaid;

  /// No description provided for @nothingToSettle.
  ///
  /// In en, this message translates to:
  /// **'There\'s nothing to pay in this group.'**
  String get nothingToSettle;

  /// No description provided for @settleNote.
  ///
  /// In en, this message translates to:
  /// **'These are suggestions with few payments. Tap one after it has been paid outside the app.'**
  String get settleNote;

  /// No description provided for @recordOther.
  ///
  /// In en, this message translates to:
  /// **'Record another payment'**
  String get recordOther;

  /// No description provided for @youPay.
  ///
  /// In en, this message translates to:
  /// **'You pay {name}'**
  String youPay(String name);

  /// No description provided for @paysYou.
  ///
  /// In en, this message translates to:
  /// **'{name} pays you'**
  String paysYou(String name);

  /// No description provided for @paysName.
  ///
  /// In en, this message translates to:
  /// **'{from} pays {to}'**
  String paysName(String from, String to);

  /// No description provided for @recordPayment.
  ///
  /// In en, this message translates to:
  /// **'Record a payment'**
  String get recordPayment;

  /// No description provided for @doesntSend.
  ///
  /// In en, this message translates to:
  /// **'This doesn\'t send money'**
  String get doesntSend;

  /// No description provided for @doesntSendBody.
  ///
  /// In en, this message translates to:
  /// **'Record a payment that already happened, such as cash or UPI.'**
  String get doesntSendBody;

  /// No description provided for @whoReceived.
  ///
  /// In en, this message translates to:
  /// **'Who received it?'**
  String get whoReceived;

  /// No description provided for @mostFits.
  ///
  /// In en, this message translates to:
  /// **'The most that fits is {limit}.'**
  String mostFits(String limit);

  /// No description provided for @countsAtOnce.
  ///
  /// In en, this message translates to:
  /// **'It counts as soon as it\'s saved, because you keep this record.'**
  String get countsAtOnce;

  /// No description provided for @savePayment.
  ///
  /// In en, this message translates to:
  /// **'Save payment'**
  String get savePayment;

  /// No description provided for @removePaymentAsk.
  ///
  /// In en, this message translates to:
  /// **'Remove this payment?'**
  String get removePaymentAsk;

  /// No description provided for @removePaymentBody.
  ///
  /// In en, this message translates to:
  /// **'The amount counts as owed again. The history shows that it was removed.'**
  String get removePaymentBody;

  /// No description provided for @activityEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get activityEmpty;

  /// No description provided for @activityEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Everything you record appears here, newest first.'**
  String get activityEmptyBody;

  /// No description provided for @nothingMatches.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches'**
  String get nothingMatches;

  /// No description provided for @nothingMatchesBody.
  ///
  /// In en, this message translates to:
  /// **'Change or clear the filter.'**
  String get nothingMatchesBody;

  /// No description provided for @eventCorrected.
  ///
  /// In en, this message translates to:
  /// **'{name} was edited'**
  String eventCorrected(String name);

  /// No description provided for @eventDeleted.
  ///
  /// In en, this message translates to:
  /// **'{name} was deleted'**
  String eventDeleted(String name);

  /// No description provided for @eventBroughtBack.
  ///
  /// In en, this message translates to:
  /// **'{name} was brought back'**
  String eventBroughtBack(String name);

  /// No description provided for @eventRemoved.
  ///
  /// In en, this message translates to:
  /// **'{name} was removed'**
  String eventRemoved(String name);

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @filter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filter;

  /// No description provided for @filterOn.
  ///
  /// In en, this message translates to:
  /// **'Filter is on'**
  String get filterOn;

  /// No description provided for @showMore.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get showMore;

  /// No description provided for @kind.
  ///
  /// In en, this message translates to:
  /// **'Kind'**
  String get kind;

  /// No description provided for @status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get status;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @any.
  ///
  /// In en, this message translates to:
  /// **'Any'**
  String get any;

  /// No description provided for @current.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get current;

  /// No description provided for @person.
  ///
  /// In en, this message translates to:
  /// **'Person'**
  String get person;

  /// No description provided for @everyone.
  ///
  /// In en, this message translates to:
  /// **'Everyone'**
  String get everyone;

  /// No description provided for @group.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get group;

  /// No description provided for @from.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get from;

  /// No description provided for @to.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get to;

  /// No description provided for @show.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get show;

  /// No description provided for @backup.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get backup;

  /// No description provided for @lastBackup.
  ///
  /// In en, this message translates to:
  /// **'Last backup'**
  String get lastBackup;

  /// No description provided for @never.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get never;

  /// No description provided for @todayWord.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get todayWord;

  /// No description provided for @neverBody.
  ///
  /// In en, this message translates to:
  /// **'If you lose this phone, your records are gone.'**
  String get neverBody;

  /// No description provided for @madeOnChanged.
  ///
  /// In en, this message translates to:
  /// **'Made on {day}. You\'ve changed records since then.'**
  String madeOnChanged(String day);

  /// No description provided for @madeOnSame.
  ///
  /// In en, this message translates to:
  /// **'Made on {day}. Nothing has changed since then.'**
  String madeOnSame(String day);

  /// No description provided for @madeOnRestored.
  ///
  /// In en, this message translates to:
  /// **'Made on {day}. You\'ve restored other records since then.'**
  String madeOnRestored(String day);

  /// No description provided for @noneSinceRestore.
  ///
  /// In en, this message translates to:
  /// **'None since you restored'**
  String get noneSinceRestore;

  /// No description provided for @restoredCopy.
  ///
  /// In en, this message translates to:
  /// **'The backup file you restored is your only copy outside this phone. Keep it.'**
  String get restoredCopy;

  /// No description provided for @restoredCopyChanged.
  ///
  /// In en, this message translates to:
  /// **'You\'ve changed records since you restored. They aren\'t in a backup file yet.'**
  String get restoredCopyChanged;

  /// No description provided for @lastRestore.
  ///
  /// In en, this message translates to:
  /// **'Last restore'**
  String get lastRestore;

  /// No description provided for @lastRestoreBody.
  ///
  /// In en, this message translates to:
  /// **'Restored on {day}, from a backup made on {made}'**
  String lastRestoreBody(String day, String made);

  /// No description provided for @madeOn.
  ///
  /// In en, this message translates to:
  /// **'Made on {day}'**
  String madeOn(String day);

  /// No description provided for @backUpNow.
  ///
  /// In en, this message translates to:
  /// **'Back up now'**
  String get backUpNow;

  /// No description provided for @backUpFirst.
  ///
  /// In en, this message translates to:
  /// **'Back up first'**
  String get backUpFirst;

  /// No description provided for @safetyBackups.
  ///
  /// In en, this message translates to:
  /// **'Safety backups'**
  String get safetyBackups;

  /// No description provided for @remindOld.
  ///
  /// In en, this message translates to:
  /// **'Remind me when it\'s old'**
  String get remindOld;

  /// No description provided for @whatsIncluded.
  ///
  /// In en, this message translates to:
  /// **'What\'s included'**
  String get whatsIncluded;

  /// No description provided for @whatsIncludedBody.
  ///
  /// In en, this message translates to:
  /// **'Private entries, local groups, their history, and settings. App lock stays with this phone and isn\'t included.'**
  String get whatsIncludedBody;

  /// No description provided for @choosePass.
  ///
  /// In en, this message translates to:
  /// **'Choose a passphrase'**
  String get choosePass;

  /// No description provided for @passphrase.
  ///
  /// In en, this message translates to:
  /// **'Passphrase'**
  String get passphrase;

  /// No description provided for @passHelp.
  ///
  /// In en, this message translates to:
  /// **'At least 12 characters. Four or more unrelated words are easier to remember.'**
  String get passHelp;

  /// No description provided for @passShort.
  ///
  /// In en, this message translates to:
  /// **'Use at least {count} characters.'**
  String passShort(int count);

  /// No description provided for @typeAgain.
  ///
  /// In en, this message translates to:
  /// **'Type it again'**
  String get typeAgain;

  /// No description provided for @passDiffer.
  ///
  /// In en, this message translates to:
  /// **'The two don\'t match.'**
  String get passDiffer;

  /// No description provided for @showPass.
  ///
  /// In en, this message translates to:
  /// **'Show passphrase'**
  String get showPass;

  /// No description provided for @showPassBody.
  ///
  /// In en, this message translates to:
  /// **'Check that nobody can see your screen'**
  String get showPassBody;

  /// No description provided for @tooShort.
  ///
  /// In en, this message translates to:
  /// **'Too short'**
  String get tooShort;

  /// No description provided for @weak.
  ///
  /// In en, this message translates to:
  /// **'Easy to guess'**
  String get weak;

  /// No description provided for @fair.
  ///
  /// In en, this message translates to:
  /// **'Acceptable'**
  String get fair;

  /// No description provided for @strong.
  ///
  /// In en, this message translates to:
  /// **'Strong'**
  String get strong;

  /// No description provided for @characters.
  ///
  /// In en, this message translates to:
  /// **'{count} characters'**
  String characters(int count);

  /// No description provided for @cantRecover.
  ///
  /// In en, this message translates to:
  /// **'We can\'t recover it'**
  String get cantRecover;

  /// No description provided for @cantRecoverBody.
  ///
  /// In en, this message translates to:
  /// **'Without this passphrase, nobody can open the backup, including us. We don\'t save it, not even as a draft.'**
  String get cantRecoverBody;

  /// No description provided for @chooseWhere.
  ///
  /// In en, this message translates to:
  /// **'Choose where to save'**
  String get chooseWhere;

  /// No description provided for @makingBackup.
  ///
  /// In en, this message translates to:
  /// **'Making the backup'**
  String get makingBackup;

  /// No description provided for @backupMade.
  ///
  /// In en, this message translates to:
  /// **'Backup made and checked'**
  String get backupMade;

  /// No description provided for @savedWhere.
  ///
  /// In en, this message translates to:
  /// **'Saved where you chose. If you move or delete it, we won\'t know.'**
  String get savedWhere;

  /// No description provided for @cantOpenBackup.
  ///
  /// In en, this message translates to:
  /// **'The backup can\'t be opened'**
  String get cantOpenBackup;

  /// No description provided for @wrongPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Wrong passphrase, or the file is damaged.'**
  String get wrongPassphrase;

  /// No description provided for @newerBackup.
  ///
  /// In en, this message translates to:
  /// **'It was made by a newer version of the app. Install the latest version first.'**
  String get newerBackup;

  /// No description provided for @notABackup.
  ///
  /// In en, this message translates to:
  /// **'This isn\'t a complete Samvahi backup file.'**
  String get notABackup;

  /// No description provided for @notEnoughSpace.
  ///
  /// In en, this message translates to:
  /// **'Not enough space'**
  String get notEnoughSpace;

  /// No description provided for @didntWork.
  ///
  /// In en, this message translates to:
  /// **'That didn\'t work'**
  String get didntWork;

  /// No description provided for @didntWorkBody.
  ///
  /// In en, this message translates to:
  /// **'Your records haven\'t changed. Try again.'**
  String get didntWorkBody;

  /// No description provided for @nothingChanged.
  ///
  /// In en, this message translates to:
  /// **'Nothing was changed.'**
  String get nothingChanged;

  /// No description provided for @chooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose the backup file'**
  String get chooseFile;

  /// No description provided for @fileChosen.
  ///
  /// In en, this message translates to:
  /// **'File chosen'**
  String get fileChosen;

  /// No description provided for @chooseFileBody.
  ///
  /// In en, this message translates to:
  /// **'It opens your phone\'s file list'**
  String get chooseFileBody;

  /// No description provided for @checkBackup.
  ///
  /// In en, this message translates to:
  /// **'Check the backup'**
  String get checkBackup;

  /// No description provided for @checking.
  ///
  /// In en, this message translates to:
  /// **'Checking'**
  String get checking;

  /// No description provided for @beforeRestore.
  ///
  /// In en, this message translates to:
  /// **'Before you restore'**
  String get beforeRestore;

  /// No description provided for @inBackup.
  ///
  /// In en, this message translates to:
  /// **'In the backup'**
  String get inBackup;

  /// No description provided for @onPhoneNow.
  ///
  /// In en, this message translates to:
  /// **'On this phone now'**
  String get onPhoneNow;

  /// No description provided for @phoneLocked.
  ///
  /// In en, this message translates to:
  /// **'A locked file that we can\'t open. It will be kept.'**
  String get phoneLocked;

  /// No description provided for @newerLeaveBody.
  ///
  /// In en, this message translates to:
  /// **'They\'ll be in the safety backup we make first.'**
  String get newerLeaveBody;

  /// No description provided for @neverMixes.
  ///
  /// In en, this message translates to:
  /// **'Restoring replaces your records and never mixes the two.'**
  String get neverMixes;

  /// No description provided for @replaceAsk.
  ///
  /// In en, this message translates to:
  /// **'Replace the records on this phone?'**
  String get replaceAsk;

  /// No description provided for @replaceBody.
  ///
  /// In en, this message translates to:
  /// **'We first keep your current records as a safety backup on this phone, and check that it opens.'**
  String get replaceBody;

  /// No description provided for @replaceLocked.
  ///
  /// In en, this message translates to:
  /// **'The current file stays on this phone as a safety backup, but the app can\'t open it now.'**
  String get replaceLocked;

  /// No description provided for @restoring.
  ///
  /// In en, this message translates to:
  /// **'Restoring'**
  String get restoring;

  /// No description provided for @stepOf.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {all}'**
  String stepOf(int step, int all);

  /// No description provided for @stageSafety.
  ///
  /// In en, this message translates to:
  /// **'Checking your current records'**
  String get stageSafety;

  /// No description provided for @stageBuilding.
  ///
  /// In en, this message translates to:
  /// **'Building the restored records'**
  String get stageBuilding;

  /// No description provided for @stageSwitching.
  ///
  /// In en, this message translates to:
  /// **'Switching to the restored records'**
  String get stageSwitching;

  /// No description provided for @stopRestore.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopRestore;

  /// No description provided for @stoppingRestore.
  ///
  /// In en, this message translates to:
  /// **'Stopping'**
  String get stoppingRestore;

  /// No description provided for @canStop.
  ///
  /// In en, this message translates to:
  /// **'You can stop until the last step. Your records stay as they are.'**
  String get canStop;

  /// No description provided for @cantStop.
  ///
  /// In en, this message translates to:
  /// **'This step can\'t be stopped, because the app is changing which records it opens. It only takes a moment.'**
  String get cantStop;

  /// No description provided for @restoreStopped.
  ///
  /// In en, this message translates to:
  /// **'Restore stopped'**
  String get restoreStopped;

  /// No description provided for @restoreStoppedBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing was changed.'**
  String get restoreStoppedBody;

  /// No description provided for @powerNote.
  ///
  /// In en, this message translates to:
  /// **'If the phone turns off, you\'ll have either your old records or the restored ones, complete.'**
  String get powerNote;

  /// No description provided for @restored.
  ///
  /// In en, this message translates to:
  /// **'Records restored'**
  String get restored;

  /// No description provided for @safetyKept.
  ///
  /// In en, this message translates to:
  /// **'Safety backup kept'**
  String get safetyKept;

  /// No description provided for @safetyKeptBody.
  ///
  /// In en, this message translates to:
  /// **'Your records from before are in Safety backups.'**
  String get safetyKeptBody;

  /// No description provided for @noSafety.
  ///
  /// In en, this message translates to:
  /// **'No safety backups'**
  String get noSafety;

  /// No description provided for @noSafetyBody.
  ///
  /// In en, this message translates to:
  /// **'One is made each time you restore a backup.'**
  String get noSafetyBody;

  /// No description provided for @keptOn.
  ///
  /// In en, this message translates to:
  /// **'Replaced on {day}'**
  String keptOn(String day);

  /// No description provided for @lockedFile.
  ///
  /// In en, this message translates to:
  /// **'Locked file without a key'**
  String get lockedFile;

  /// No description provided for @safetyNote.
  ///
  /// In en, this message translates to:
  /// **'A safety backup is lost with the phone. Make a normal backup too.'**
  String get safetyNote;

  /// No description provided for @safetyUntil.
  ///
  /// In en, this message translates to:
  /// **'It\'s kept until you delete it.'**
  String get safetyUntil;

  /// No description provided for @goBackToIt.
  ///
  /// In en, this message translates to:
  /// **'Go back to it'**
  String get goBackToIt;

  /// No description provided for @goBackToItBody.
  ///
  /// In en, this message translates to:
  /// **'Your current records become a safety backup'**
  String get goBackToItBody;

  /// No description provided for @deleteSafetyAsk.
  ///
  /// In en, this message translates to:
  /// **'Delete this safety backup?'**
  String get deleteSafetyAsk;

  /// No description provided for @deleteSafetyBody.
  ///
  /// In en, this message translates to:
  /// **'Its records are removed from this phone. You can\'t undo it.'**
  String get deleteSafetyBody;

  /// No description provided for @deleteLockedBody.
  ///
  /// In en, this message translates to:
  /// **'If its key ever became available again, this file would be needed. You can\'t undo it.'**
  String get deleteLockedBody;

  /// No description provided for @onThisPhone.
  ///
  /// In en, this message translates to:
  /// **'On this phone'**
  String get onThisPhone;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @privacyTitle.
  ///
  /// In en, this message translates to:
  /// **'Privacy and app lock'**
  String get privacyTitle;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications and reminders'**
  String get notifications;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @samePhone.
  ///
  /// In en, this message translates to:
  /// **'Same as phone'**
  String get samePhone;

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

  /// No description provided for @help.
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get help;

  /// No description provided for @legal.
  ///
  /// In en, this message translates to:
  /// **'Legal'**
  String get legal;

  /// No description provided for @hideAmountsBody.
  ///
  /// In en, this message translates to:
  /// **'Replaces every amount with dots. An amount you\'re typing stays visible'**
  String get hideAmountsBody;

  /// No description provided for @appLock.
  ///
  /// In en, this message translates to:
  /// **'App lock'**
  String get appLock;

  /// No description provided for @appLockBody.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint, face or phone PIN'**
  String get appLockBody;

  /// No description provided for @lockAfter.
  ///
  /// In en, this message translates to:
  /// **'Lock after leaving the app'**
  String get lockAfter;

  /// No description provided for @atOnce.
  ///
  /// In en, this message translates to:
  /// **'At once'**
  String get atOnce;

  /// No description provided for @oneMinute.
  ///
  /// In en, this message translates to:
  /// **'1 minute'**
  String get oneMinute;

  /// No description provided for @fiveMinutes.
  ///
  /// In en, this message translates to:
  /// **'5 minutes'**
  String get fiveMinutes;

  /// No description provided for @recentApps.
  ///
  /// In en, this message translates to:
  /// **'Recent apps'**
  String get recentApps;

  /// No description provided for @recentNew.
  ///
  /// In en, this message translates to:
  /// **'Your records are never shown there'**
  String get recentNew;

  /// No description provided for @recentOld.
  ///
  /// In en, this message translates to:
  /// **'Covered while app lock or hidden amounts is on. Otherwise this Android version may show a preview'**
  String get recentOld;

  /// No description provided for @screenshots.
  ///
  /// In en, this message translates to:
  /// **'Screenshots'**
  String get screenshots;

  /// No description provided for @screenshotsNew.
  ///
  /// In en, this message translates to:
  /// **'Blocked on passphrase, backup and locked screens'**
  String get screenshotsNew;

  /// No description provided for @screenshotsOld.
  ///
  /// In en, this message translates to:
  /// **'Blocked everywhere while app lock or hidden amounts is on, because of this Android version'**
  String get screenshotsOld;

  /// No description provided for @keyProtection.
  ///
  /// In en, this message translates to:
  /// **'Key protection'**
  String get keyProtection;

  /// No description provided for @keyStrongBox.
  ///
  /// In en, this message translates to:
  /// **'Separate security chip'**
  String get keyStrongBox;

  /// No description provided for @keyHardware.
  ///
  /// In en, this message translates to:
  /// **'Secure hardware'**
  String get keyHardware;

  /// No description provided for @keySoftware.
  ///
  /// In en, this message translates to:
  /// **'Software only. This phone offers no secure hardware for it'**
  String get keySoftware;

  /// No description provided for @keyUnknown.
  ///
  /// In en, this message translates to:
  /// **'This phone doesn\'t say'**
  String get keyUnknown;

  /// No description provided for @cantDo.
  ///
  /// In en, this message translates to:
  /// **'What these can\'t do'**
  String get cantDo;

  /// No description provided for @cantDoBody.
  ///
  /// In en, this message translates to:
  /// **'Hiding amounts isn\'t encryption. Blocking screenshots can\'t stop a photo taken with another phone. App lock can\'t protect a phone controlled by harmful software, or a screen someone else can see.'**
  String get cantDoBody;

  /// No description provided for @eraseTitle.
  ///
  /// In en, this message translates to:
  /// **'Erase private records'**
  String get eraseTitle;

  /// No description provided for @eraseSub.
  ///
  /// In en, this message translates to:
  /// **'From this phone'**
  String get eraseSub;

  /// No description provided for @eraseAsk.
  ///
  /// In en, this message translates to:
  /// **'Erase all private records?'**
  String get eraseAsk;

  /// No description provided for @eraseBody.
  ///
  /// In en, this message translates to:
  /// **'{what} will be removed from this phone, with their history. You can\'t undo it.'**
  String eraseBody(String what);

  /// No description provided for @eraseWord.
  ///
  /// In en, this message translates to:
  /// **'ERASE'**
  String get eraseWord;

  /// No description provided for @typeErase.
  ///
  /// In en, this message translates to:
  /// **'Type {word} to continue'**
  String typeErase(String word);

  /// No description provided for @eraseSafety.
  ///
  /// In en, this message translates to:
  /// **'Erase safety backups too'**
  String get eraseSafety;

  /// No description provided for @erase.
  ///
  /// In en, this message translates to:
  /// **'Erase'**
  String get erase;

  /// No description provided for @erased.
  ///
  /// In en, this message translates to:
  /// **'Your records were erased'**
  String get erased;

  /// No description provided for @androidBlocks.
  ///
  /// In en, this message translates to:
  /// **'Android is blocking notifications'**
  String get androidBlocks;

  /// No description provided for @androidBlocksBody.
  ///
  /// In en, this message translates to:
  /// **'The app still works. You won\'t see reminders.'**
  String get androidBlocksBody;

  /// No description provided for @allow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get allow;

  /// No description provided for @debtReminders.
  ///
  /// In en, this message translates to:
  /// **'Debt reminders'**
  String get debtReminders;

  /// No description provided for @backupReminders.
  ///
  /// In en, this message translates to:
  /// **'Backup reminders'**
  String get backupReminders;

  /// No description provided for @noNames.
  ///
  /// In en, this message translates to:
  /// **'Lock-screen messages never include names or amounts.'**
  String get noNames;

  /// No description provided for @reduceTransparency.
  ///
  /// In en, this message translates to:
  /// **'Reduce transparency'**
  String get reduceTransparency;

  /// No description provided for @reduceTransparencyBody.
  ///
  /// In en, this message translates to:
  /// **'Uses solid surfaces'**
  String get reduceTransparencyBody;

  /// No description provided for @reduceMotion.
  ///
  /// In en, this message translates to:
  /// **'Reduce motion'**
  String get reduceMotion;

  /// No description provided for @reduceMotionBody.
  ///
  /// In en, this message translates to:
  /// **'Your phone\'s own setting is always followed'**
  String get reduceMotionBody;

  /// No description provided for @helpWords.
  ///
  /// In en, this message translates to:
  /// **'What do \"to you\" and \"from you\" mean?'**
  String get helpWords;

  /// No description provided for @helpWordsBody.
  ///
  /// In en, this message translates to:
  /// **'\"To you\" is money you expect to get. \"From you\" is money you still have to pay.\nThese amounts are only what you wrote down. Nobody else has confirmed them.\nThe app doesn\'t add them together, because money you expect isn\'t money you have.'**
  String get helpWordsBody;

  /// No description provided for @helpProof.
  ///
  /// In en, this message translates to:
  /// **'Is an entry proof of payment?'**
  String get helpProof;

  /// No description provided for @helpProofBody.
  ///
  /// In en, this message translates to:
  /// **'No. The app records what you tell it. It can\'t see your bank, UPI or cash.\nIf an amount is unclear, check it with the other person before anyone pays again.'**
  String get helpProofBody;

  /// No description provided for @helpLost.
  ///
  /// In en, this message translates to:
  /// **'I lost my phone'**
  String get helpLost;

  /// No description provided for @helpLostBody.
  ///
  /// In en, this message translates to:
  /// **'Your records were only on that phone and in backups you made. We don\'t have a copy.\nWith a backup file and its passphrase, you can restore them on another phone.\nWithout a backup, they can\'t be recovered.\nThe records on the lost phone are encrypted. How safe they are also depends on its screen lock.'**
  String get helpLostBody;

  /// No description provided for @previewOwnOnly.
  ///
  /// In en, this message translates to:
  /// **'Only your own amount is shown, because you’ve left this group.'**
  String get previewOwnOnly;

  /// No description provided for @helpGoogle.
  ///
  /// In en, this message translates to:
  /// **'I can’t use my Google account'**
  String get helpGoogle;

  /// No description provided for @helpGoogleBody.
  ///
  /// In en, this message translates to:
  /// **'Google is the only way to sign in. No one can give you access by name, email or a support request, because the app can’t prove who you are.\nIf the problem is temporary, a phone that is still signed in shows its saved shared records. Entries waiting to be sent stay on that phone.\nIf the account is gone for good, you can’t get back into its shared accounts and groups. The other people keep their records. Unsent entries can be seen on a phone that still has them, but never sent from another account.\nPrivate records and local groups don’t depend on Google. They stay on your phone and in your backups.'**
  String get helpGoogleBody;

  /// No description provided for @helpNew.
  ///
  /// In en, this message translates to:
  /// **'I have a new phone'**
  String get helpNew;

  /// No description provided for @helpNewBody.
  ///
  /// In en, this message translates to:
  /// **'On the old phone, make a backup and save it where the new phone can reach it.\nOn the new phone, install the app, then choose Settings, Backup, Restore a backup.\nCheck your records before you erase the old phone.'**
  String get helpNewBody;

  /// No description provided for @helpPass.
  ///
  /// In en, this message translates to:
  /// **'I forgot my backup passphrase'**
  String get helpPass;

  /// No description provided for @helpPassBody.
  ///
  /// In en, this message translates to:
  /// **'We can\'t open the backup or reset its passphrase. Nobody can.\nIf your records are still on this phone, make a new backup with a new passphrase.'**
  String get helpPassBody;

  /// No description provided for @privacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacyPolicy;

  /// No description provided for @terms.
  ///
  /// In en, this message translates to:
  /// **'Terms'**
  String get terms;

  /// No description provided for @licences.
  ///
  /// In en, this message translates to:
  /// **'Open-source licences'**
  String get licences;

  /// No description provided for @legalNote.
  ///
  /// In en, this message translates to:
  /// **'This app records what you tell it. It isn\'t a bank, wallet or lender, and a record isn\'t proof of payment.'**
  String get legalNote;

  /// No description provided for @daysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Yesterday} other{{count} days ago}}'**
  String daysAgo(int count);

  /// No description provided for @afterDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{After 1 day} other{After {count} days}}'**
  String afterDays(int count);

  /// No description provided for @recordCounts.
  ///
  /// In en, this message translates to:
  /// **'{entries, plural, =1{1 private entry} other{{entries} private entries}} and {groups, plural, =1{1 local group} other{{groups} local groups}}'**
  String recordCounts(int entries, int groups);

  /// No description provided for @newerLeave.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 newer change will leave your current records} other{{count} newer changes will leave your current records}}'**
  String newerLeave(int count);

  /// No description provided for @freeUp.
  ///
  /// In en, this message translates to:
  /// **'Free up about {count} MB, then try again. Your records haven\'\'t changed.'**
  String freeUp(int count);

  /// No description provided for @eraseSafetyBody.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 safety backup still contains these records} other{{count} safety backups still contain these records}}'**
  String eraseSafetyBody(int count);

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @developmentOnly.
  ///
  /// In en, this message translates to:
  /// **'Development version only'**
  String get developmentOnly;

  /// No description provided for @accountSends.
  ///
  /// In en, this message translates to:
  /// **'Signing in shares your name, email address and picture with Google and our server. Your own records are then saved on our server too, so they come back on a new phone; whoever runs the server is able to read them. Each account sees only its own records. Signing out shows the guest records again.'**
  String get accountSends;

  /// No description provided for @accountUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This account\'s data on this phone could not be opened. Nothing was deleted.'**
  String get accountUnavailable;

  /// No description provided for @signedIn.
  ///
  /// In en, this message translates to:
  /// **'Signed in'**
  String get signedIn;

  /// No description provided for @profileIntro.
  ///
  /// In en, this message translates to:
  /// **'Choose the name that people you share with will see. It is saved on our server when you press Save.'**
  String get profileIntro;

  /// No description provided for @displayName.
  ///
  /// In en, this message translates to:
  /// **'Name shown to others'**
  String get displayName;

  /// No description provided for @adultConfirm.
  ///
  /// In en, this message translates to:
  /// **'I am 18 or older'**
  String get adultConfirm;

  /// No description provided for @saveProfile.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveProfile;

  /// No description provided for @signOutOthers.
  ///
  /// In en, this message translates to:
  /// **'Sign out other devices'**
  String get signOutOthers;

  /// No description provided for @otherDevicesSignedOut.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No other devices were signed in} =1{1 other device signed out} other{{count} other devices signed out}}'**
  String otherDevicesSignedOut(int count);

  /// No description provided for @sessionEnded.
  ///
  /// In en, this message translates to:
  /// **'This phone was signed out. Sign in again. Nothing waiting to be sent was deleted.'**
  String get sessionEnded;

  /// No description provided for @serverFailed.
  ///
  /// In en, this message translates to:
  /// **'The server could not complete this. Check your connection and try again.'**
  String get serverFailed;

  /// No description provided for @signInGoogle.
  ///
  /// In en, this message translates to:
  /// **'Sign in with Google'**
  String get signInGoogle;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @signInFailed.
  ///
  /// In en, this message translates to:
  /// **'Sign-in did not finish. Check your connection and try again.'**
  String get signInFailed;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @unnamed.
  ///
  /// In en, this message translates to:
  /// **'Unnamed'**
  String get unnamed;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @sharedAccounts.
  ///
  /// In en, this message translates to:
  /// **'Shared accounts'**
  String get sharedAccounts;

  /// No description provided for @sharedAccount.
  ///
  /// In en, this message translates to:
  /// **'Shared account'**
  String get sharedAccount;

  /// No description provided for @noSharedAccounts.
  ///
  /// In en, this message translates to:
  /// **'No shared accounts yet'**
  String get noSharedAccounts;

  /// No description provided for @noSharedAccountsBody.
  ///
  /// In en, this message translates to:
  /// **'A shared account records money one person holds for another. Both people approve each entry.'**
  String get noSharedAccountsBody;

  /// No description provided for @inviteSomeone.
  ///
  /// In en, this message translates to:
  /// **'Invite someone'**
  String get inviteSomeone;

  /// No description provided for @enterCode.
  ///
  /// In en, this message translates to:
  /// **'Enter a code'**
  String get enterCode;

  /// No description provided for @inviteCode.
  ///
  /// In en, this message translates to:
  /// **'Invitation code'**
  String get inviteCode;

  /// No description provided for @inviteCodeBody.
  ///
  /// In en, this message translates to:
  /// **'Give this code to one person. It works once, for 24 hours, and is shown only now. You approve them before they see anything.'**
  String get inviteCodeBody;

  /// No description provided for @codeNotAccepted.
  ///
  /// In en, this message translates to:
  /// **'That code was not accepted.'**
  String get codeNotAccepted;

  /// No description provided for @askedToJoin.
  ///
  /// In en, this message translates to:
  /// **'You asked to join {name}. Tell them your check code: {code}. Nothing is shared until they approve.'**
  String askedToJoin(String name, String code);

  /// No description provided for @wantsToJoin.
  ///
  /// In en, this message translates to:
  /// **'{name} wants to join a shared account with you.'**
  String wantsToJoin(String name);

  /// No description provided for @checkCodeBody.
  ///
  /// In en, this message translates to:
  /// **'Ask them for their check code. Approve only if it is {code}.'**
  String checkCodeBody(String code);

  /// No description provided for @codesMatch.
  ///
  /// In en, this message translates to:
  /// **'The codes match, allow'**
  String get codesMatch;

  /// No description provided for @doNotAllow.
  ///
  /// In en, this message translates to:
  /// **'Do not allow'**
  String get doNotAllow;

  /// No description provided for @waitingForYou.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 entry waiting for you} other{{count} entries waiting for you}}'**
  String waitingForYou(int count);

  /// No description provided for @yoursTheyHold.
  ///
  /// In en, this message translates to:
  /// **'Your money held by {name}'**
  String yoursTheyHold(String name);

  /// No description provided for @theirsYouHold.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s money held by you'**
  String theirsYouHold(String name);

  /// No description provided for @confirmedOnly.
  ///
  /// In en, this message translates to:
  /// **'Only entries you have both approved are counted.'**
  String get confirmedOnly;

  /// No description provided for @waitingToSend.
  ///
  /// In en, this message translates to:
  /// **'An entry is waiting to be sent. It is not confirmed.'**
  String get waitingToSend;

  /// No description provided for @addSharedEntry.
  ///
  /// In en, this message translates to:
  /// **'Add an entry'**
  String get addSharedEntry;

  /// No description provided for @whoseMoney.
  ///
  /// In en, this message translates to:
  /// **'Whose money'**
  String get whoseMoney;

  /// No description provided for @yourMoney.
  ///
  /// In en, this message translates to:
  /// **'Your money'**
  String get yourMoney;

  /// No description provided for @theirMoney.
  ///
  /// In en, this message translates to:
  /// **'Their money'**
  String get theirMoney;

  /// No description provided for @kindHandedOver.
  ///
  /// In en, this message translates to:
  /// **'Handed over to hold'**
  String get kindHandedOver;

  /// No description provided for @kindReturned.
  ///
  /// In en, this message translates to:
  /// **'Given back'**
  String get kindReturned;

  /// No description provided for @kindOpening.
  ///
  /// In en, this message translates to:
  /// **'Held from before'**
  String get kindOpening;

  /// No description provided for @otherMustApprove.
  ///
  /// In en, this message translates to:
  /// **'Nothing changes until the other person approves.'**
  String get otherMustApprove;

  /// No description provided for @stateConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Approved by both'**
  String get stateConfirmed;

  /// No description provided for @stateWaitingThem.
  ///
  /// In en, this message translates to:
  /// **'Waiting for their approval'**
  String get stateWaitingThem;

  /// No description provided for @stateWaitingYou.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your approval'**
  String get stateWaitingYou;

  /// No description provided for @stateDisputed.
  ///
  /// In en, this message translates to:
  /// **'Disputed'**
  String get stateDisputed;

  /// No description provided for @stateRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get stateRejected;

  /// No description provided for @stateCancelled.
  ///
  /// In en, this message translates to:
  /// **'Withdrawn'**
  String get stateCancelled;

  /// No description provided for @stateReversed.
  ///
  /// In en, this message translates to:
  /// **'Replaced by an edit'**
  String get stateReversed;

  /// No description provided for @isCorrection.
  ///
  /// In en, this message translates to:
  /// **'Edits an approved entry'**
  String get isCorrection;

  /// No description provided for @approve.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get approve;

  /// No description provided for @reject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get reject;

  /// No description provided for @disputeEntry.
  ///
  /// In en, this message translates to:
  /// **'Dispute'**
  String get disputeEntry;

  /// No description provided for @proposeChange.
  ///
  /// In en, this message translates to:
  /// **'Suggest a change'**
  String get proposeChange;

  /// No description provided for @withdraw.
  ///
  /// In en, this message translates to:
  /// **'Withdraw'**
  String get withdraw;

  /// No description provided for @correctEntry.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get correctEntry;

  /// No description provided for @sharedOffline.
  ///
  /// In en, this message translates to:
  /// **'No connection to the server. Saved information is shown, and nothing was changed there.'**
  String get sharedOffline;

  /// No description provided for @sharedLimit.
  ///
  /// In en, this message translates to:
  /// **'That is more than can be given back, counting what is already waiting.'**
  String get sharedLimit;

  /// No description provided for @sharedFixFirst.
  ///
  /// In en, this message translates to:
  /// **'This would take a balance below zero. Edit the later returns first.'**
  String get sharedFixFirst;

  /// No description provided for @sharedOutdated.
  ///
  /// In en, this message translates to:
  /// **'Someone changed this first. Check the latest entry and try again.'**
  String get sharedOutdated;

  /// No description provided for @sharedTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many tries. Wait a while and try again.'**
  String get sharedTooMany;

  /// No description provided for @sharedRefused.
  ///
  /// In en, this message translates to:
  /// **'This could not be done. Nothing was changed.'**
  String get sharedRefused;

  /// No description provided for @enterAmountAsNumber.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount from ₹0.01 to ₹1,00,00,000, such as 250 or 250.50.'**
  String get enterAmountAsNumber;

  /// No description provided for @notConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get notConnected;

  /// No description provided for @notSent.
  ///
  /// In en, this message translates to:
  /// **'Not sent'**
  String get notSent;

  /// No description provided for @noLongerAvailable.
  ///
  /// In en, this message translates to:
  /// **'No longer available'**
  String get noLongerAvailable;

  /// No description provided for @accountClosed.
  ///
  /// In en, this message translates to:
  /// **'This account is closed. Its history stays, and nothing can be added or changed.'**
  String get accountClosed;

  /// No description provided for @accountGone.
  ///
  /// In en, this message translates to:
  /// **'This account is not available to you.'**
  String get accountGone;

  /// No description provided for @block.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get block;

  /// No description provided for @unblock.
  ///
  /// In en, this message translates to:
  /// **'Unblock'**
  String get unblock;

  /// No description provided for @youBlocked.
  ///
  /// In en, this message translates to:
  /// **'You blocked {name}'**
  String youBlocked(String name);

  /// No description provided for @youBlockedBody.
  ///
  /// In en, this message translates to:
  /// **'They can\'t send you new entries or invitations. They are not told.'**
  String get youBlockedBody;

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @disconnectFrom.
  ///
  /// In en, this message translates to:
  /// **'Disconnect from {name}?'**
  String disconnectFrom(String name);

  /// No description provided for @disconnectBody.
  ///
  /// In en, this message translates to:
  /// **'The account closes for both of you and you will no longer see it. Entries waiting for approval are cancelled. This can\'t be undone. These approved amounts stay outstanding:'**
  String get disconnectBody;

  /// No description provided for @disconnectUnsent.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 entry has not been sent and will not be added.} other{{count} entries have not been sent and will not be added.}}'**
  String disconnectUnsent(int count);

  /// No description provided for @removeUnsent.
  ///
  /// In en, this message translates to:
  /// **'Remove this entry'**
  String get removeUnsent;

  /// No description provided for @unsentBill.
  ///
  /// In en, this message translates to:
  /// **'Bill not sent yet: {amount}'**
  String unsentBill(String amount);

  /// No description provided for @refusedNotice.
  ///
  /// In en, this message translates to:
  /// **'Something you added wasn\'t accepted. Open Samvahi to see why.'**
  String get refusedNotice;

  /// No description provided for @sharedActivity.
  ///
  /// In en, this message translates to:
  /// **'Shared activity'**
  String get sharedActivity;

  /// No description provided for @notifyChanges.
  ///
  /// In en, this message translates to:
  /// **'New and changed entries, bills and members'**
  String get notifyChanges;

  /// No description provided for @notifyDisputes.
  ///
  /// In en, this message translates to:
  /// **'Disputes'**
  String get notifyDisputes;

  /// No description provided for @notifyPayments.
  ///
  /// In en, this message translates to:
  /// **'Payments'**
  String get notifyPayments;

  /// No description provided for @checkingSent.
  ///
  /// In en, this message translates to:
  /// **'Checking with the server. Don’t enter it again; it is applied only once.'**
  String get checkingSent;

  /// No description provided for @noAnswer.
  ///
  /// In en, this message translates to:
  /// **'No answer from the server, so it may or may not have gone through. Try again: it won’t be done twice.'**
  String get noAnswer;

  /// No description provided for @unsentPayment.
  ///
  /// In en, this message translates to:
  /// **'Payment not sent yet: {amount}'**
  String unsentPayment(String amount);

  /// No description provided for @invitationOpen.
  ///
  /// In en, this message translates to:
  /// **'An invitation is waiting for someone to use its code.'**
  String get invitationOpen;

  /// No description provided for @cancelInvitation.
  ///
  /// In en, this message translates to:
  /// **'Cancel the invitation'**
  String get cancelInvitation;

  /// No description provided for @heldByOthers.
  ///
  /// In en, this message translates to:
  /// **'Your money held by others'**
  String get heldByOthers;

  /// No description provided for @heldForOthers.
  ///
  /// In en, this message translates to:
  /// **'Others\' money you hold'**
  String get heldForOthers;

  /// No description provided for @labelShared.
  ///
  /// In en, this message translates to:
  /// **'Shared'**
  String get labelShared;

  /// No description provided for @signInToShare.
  ///
  /// In en, this message translates to:
  /// **'To record money you and another person both approve'**
  String get signInToShare;

  /// No description provided for @loadingShared.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loadingShared;

  /// No description provided for @sharedSaved.
  ///
  /// In en, this message translates to:
  /// **'Not connected. Showing what was saved.'**
  String get sharedSaved;

  /// No description provided for @inviteOrEnter.
  ///
  /// In en, this message translates to:
  /// **'Invite someone, or enter their code'**
  String get inviteOrEnter;

  /// No description provided for @openShared.
  ///
  /// In en, this message translates to:
  /// **'People you share with'**
  String get openShared;

  /// No description provided for @sharedWith.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{With 1 person} other{With {count} people}}'**
  String sharedWith(int count);

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @reports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get reports;

  /// No description provided for @reportDebts.
  ///
  /// In en, this message translates to:
  /// **'Private debts'**
  String get reportDebts;

  /// No description provided for @reportGroups.
  ///
  /// In en, this message translates to:
  /// **'Local groups'**
  String get reportGroups;

  /// No description provided for @exportCsv.
  ///
  /// In en, this message translates to:
  /// **'Export as a spreadsheet file'**
  String get exportCsv;

  /// No description provided for @exportWarning.
  ///
  /// In en, this message translates to:
  /// **'The file is not encrypted. Anyone who gets it can read the names, amounts and notes, even while amounts are hidden here.'**
  String get exportWarning;

  /// No description provided for @exportAnyway.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get exportAnyway;

  /// No description provided for @exported.
  ///
  /// In en, this message translates to:
  /// **'File saved'**
  String get exported;

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'The file couldn’t be saved. Nothing in your records changed.'**
  String get exportFailed;

  /// No description provided for @nothingToReport.
  ///
  /// In en, this message translates to:
  /// **'Nothing to report yet.'**
  String get nothingToReport;

  /// No description provided for @csvDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get csvDate;

  /// No description provided for @csvWith.
  ///
  /// In en, this message translates to:
  /// **'With'**
  String get csvWith;

  /// No description provided for @csvWhose.
  ///
  /// In en, this message translates to:
  /// **'Whose money'**
  String get csvWhose;

  /// No description provided for @csvAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount (INR)'**
  String get csvAmount;

  /// No description provided for @csvNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get csvNote;

  /// No description provided for @csvRepayment.
  ///
  /// In en, this message translates to:
  /// **'Repayment'**
  String get csvRepayment;

  /// No description provided for @csvPaidBy.
  ///
  /// In en, this message translates to:
  /// **'Paid by'**
  String get csvPaidBy;

  /// No description provided for @csvPaidTo.
  ///
  /// In en, this message translates to:
  /// **'Paid to'**
  String get csvPaidTo;

  /// No description provided for @matchingEntries.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Name matches} =1{1 matching entry} other{{count} matching entries}}'**
  String matchingEntries(int count);

  /// No description provided for @deleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get deleteAccount;

  /// No description provided for @deleteAccountBody.
  ///
  /// In en, this message translates to:
  /// **'Your sign-in, name, notes and online backup are removed, and your shared accounts close. Entries you both approved stay for the other person, without your name; they may still know it was you. Your own records stay on this phone, as guest records. This can’t be undone.'**
  String get deleteAccountBody;

  /// No description provided for @deleteAccountYes.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get deleteAccountYes;

  /// No description provided for @accountDeleted.
  ///
  /// In en, this message translates to:
  /// **'Your account was deleted.'**
  String get accountDeleted;

  /// No description provided for @signInAgainToDelete.
  ///
  /// In en, this message translates to:
  /// **'For safety, sign out, sign in again, and delete within 10 minutes.'**
  String get signInAgainToDelete;

  /// No description provided for @sendUnsentFirst.
  ///
  /// In en, this message translates to:
  /// **'Some shared entries haven’t been sent. Send or remove them in Shared accounts first. Nothing was deleted.'**
  String get sendUnsentFirst;

  /// No description provided for @sharedGroups.
  ///
  /// In en, this message translates to:
  /// **'Shared groups'**
  String get sharedGroups;

  /// No description provided for @noSharedGroups.
  ///
  /// In en, this message translates to:
  /// **'No shared groups yet'**
  String get noSharedGroups;

  /// No description provided for @noSharedGroupsBody.
  ///
  /// In en, this message translates to:
  /// **'Start one, or join with a code someone sends you.'**
  String get noSharedGroupsBody;

  /// No description provided for @newSharedGroup.
  ///
  /// In en, this message translates to:
  /// **'New shared group'**
  String get newSharedGroup;

  /// No description provided for @joinGroup.
  ///
  /// In en, this message translates to:
  /// **'Join with a code'**
  String get joinGroup;

  /// No description provided for @createGroup.
  ///
  /// In en, this message translates to:
  /// **'Create group'**
  String get createGroup;

  /// No description provided for @askedToJoinGroup.
  ///
  /// In en, this message translates to:
  /// **'You asked to join {group}, invited by {name}. Tell them your check code: {code}. You see nothing until they approve.'**
  String askedToJoinGroup(String group, String name, String code);

  /// No description provided for @wantsToJoinGroup.
  ///
  /// In en, this message translates to:
  /// **'{name} wants to join this group.'**
  String wantsToJoinGroup(String name);

  /// No description provided for @wantsToBeGuest.
  ///
  /// In en, this message translates to:
  /// **'{name} says they are {guest}. Approving gives them that guest’s history.'**
  String wantsToBeGuest(String name, String guest);

  /// No description provided for @youAreOwed.
  ///
  /// In en, this message translates to:
  /// **'The group owes you'**
  String get youAreOwed;

  /// No description provided for @youOwe.
  ///
  /// In en, this message translates to:
  /// **'You owe the group'**
  String get youOwe;

  /// No description provided for @nothingBetween.
  ///
  /// In en, this message translates to:
  /// **'Nothing confirmed is owed'**
  String get nothingBetween;

  /// No description provided for @underDispute.
  ///
  /// In en, this message translates to:
  /// **'Under dispute'**
  String get underDispute;

  /// No description provided for @groupBalances.
  ///
  /// In en, this message translates to:
  /// **'Who owes what'**
  String get groupBalances;

  /// No description provided for @isOwed.
  ///
  /// In en, this message translates to:
  /// **'is owed'**
  String get isOwed;

  /// No description provided for @owesGroup.
  ///
  /// In en, this message translates to:
  /// **'owes'**
  String get owesGroup;

  /// No description provided for @settledUp.
  ///
  /// In en, this message translates to:
  /// **'nothing owed'**
  String get settledUp;

  /// No description provided for @waysToSettle.
  ///
  /// In en, this message translates to:
  /// **'Ways to settle'**
  String get waysToSettle;

  /// No description provided for @canPay.
  ///
  /// In en, this message translates to:
  /// **'{from} can pay {to}'**
  String canPay(String from, String to);

  /// No description provided for @suggestionNotPaid.
  ///
  /// In en, this message translates to:
  /// **'These are suggestions. Nothing has been paid.'**
  String get suggestionNotPaid;

  /// No description provided for @groupBills.
  ///
  /// In en, this message translates to:
  /// **'Bills'**
  String get groupBills;

  /// No description provided for @groupPayments.
  ///
  /// In en, this message translates to:
  /// **'Payments'**
  String get groupPayments;

  /// No description provided for @addGroupBill.
  ///
  /// In en, this message translates to:
  /// **'Add a bill'**
  String get addGroupBill;

  /// No description provided for @paidByName.
  ///
  /// In en, this message translates to:
  /// **'Paid by {name}'**
  String paidByName(String name);

  /// No description provided for @sharedBy.
  ///
  /// In en, this message translates to:
  /// **'Shared by'**
  String get sharedBy;

  /// No description provided for @billCancelled.
  ///
  /// In en, this message translates to:
  /// **'Removed'**
  String get billCancelled;

  /// No description provided for @disputeBill.
  ///
  /// In en, this message translates to:
  /// **'Dispute'**
  String get disputeBill;

  /// No description provided for @withdrawDispute.
  ///
  /// In en, this message translates to:
  /// **'Withdraw dispute'**
  String get withdrawDispute;

  /// No description provided for @disputedByNames.
  ///
  /// In en, this message translates to:
  /// **'Disputed by {names}'**
  String disputedByNames(String names);

  /// No description provided for @editBill.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editBill;

  /// No description provided for @removeBill.
  ///
  /// In en, this message translates to:
  /// **'Remove bill'**
  String get removeBill;

  /// No description provided for @removeBillBody.
  ///
  /// In en, this message translates to:
  /// **'Balances are worked out again. Payments already made stay, so someone may now be owed money.'**
  String get removeBillBody;

  /// No description provided for @paidTo.
  ///
  /// In en, this message translates to:
  /// **'{from} paid {to}'**
  String paidTo(String from, String to);

  /// No description provided for @payPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the receiver'**
  String get payPending;

  /// No description provided for @payConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed by the receiver'**
  String get payConfirmed;

  /// No description provided for @payOnBehalf.
  ///
  /// In en, this message translates to:
  /// **'Recorded for someone who can’t confirm'**
  String get payOnBehalf;

  /// No description provided for @payAcknowledged.
  ///
  /// In en, this message translates to:
  /// **'Acknowledged by an admin'**
  String get payAcknowledged;

  /// No description provided for @payDisputed.
  ///
  /// In en, this message translates to:
  /// **'Disputed by the receiver'**
  String get payDisputed;

  /// No description provided for @payCannotConfirm.
  ///
  /// In en, this message translates to:
  /// **'Can’t be confirmed: balances changed'**
  String get payCannotConfirm;

  /// No description provided for @payReplaced.
  ///
  /// In en, this message translates to:
  /// **'Replaced by another record'**
  String get payReplaced;

  /// No description provided for @payClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get payClosed;

  /// No description provided for @payRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get payRejected;

  /// No description provided for @payCancelled.
  ///
  /// In en, this message translates to:
  /// **'Withdrawn'**
  String get payCancelled;

  /// No description provided for @payReversed.
  ///
  /// In en, this message translates to:
  /// **'Reversed'**
  String get payReversed;

  /// No description provided for @reversalAsked.
  ///
  /// In en, this message translates to:
  /// **'{name} asked to reverse this'**
  String reversalAsked(String name);

  /// No description provided for @stepConfirm.
  ///
  /// In en, this message translates to:
  /// **'I received it'**
  String get stepConfirm;

  /// No description provided for @stepReject.
  ///
  /// In en, this message translates to:
  /// **'I didn’t receive it'**
  String get stepReject;

  /// No description provided for @stepCancel.
  ///
  /// In en, this message translates to:
  /// **'Withdraw'**
  String get stepCancel;

  /// No description provided for @stepAcknowledge.
  ///
  /// In en, this message translates to:
  /// **'Acknowledge for them'**
  String get stepAcknowledge;

  /// No description provided for @stepWithdrawAck.
  ///
  /// In en, this message translates to:
  /// **'Withdraw acknowledgement'**
  String get stepWithdrawAck;

  /// No description provided for @stepDispute.
  ///
  /// In en, this message translates to:
  /// **'Dispute'**
  String get stepDispute;

  /// No description provided for @stepReverse.
  ///
  /// In en, this message translates to:
  /// **'Ask to reverse'**
  String get stepReverse;

  /// No description provided for @stepAgreeReverse.
  ///
  /// In en, this message translates to:
  /// **'Agree to reverse'**
  String get stepAgreeReverse;

  /// No description provided for @stepNotPaid.
  ///
  /// In en, this message translates to:
  /// **'No money changed hands'**
  String get stepNotPaid;

  /// No description provided for @stepElsewhere.
  ///
  /// In en, this message translates to:
  /// **'Settled outside this group'**
  String get stepElsewhere;

  /// No description provided for @stepRecordRest.
  ///
  /// In en, this message translates to:
  /// **'Record the part still owed'**
  String get stepRecordRest;

  /// No description provided for @cannotConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'If money already changed hands, don’t pay again. Record the part still owed, or say how it was settled.'**
  String get cannotConfirmBody;

  /// No description provided for @members.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get members;

  /// No description provided for @roleOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get roleOwner;

  /// No description provided for @roleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get roleAdmin;

  /// No description provided for @roleMember.
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get roleMember;

  /// No description provided for @guestTag.
  ///
  /// In en, this message translates to:
  /// **'Guest'**
  String get guestTag;

  /// No description provided for @leftTag.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get leftTag;

  /// No description provided for @disconnectedTag.
  ///
  /// In en, this message translates to:
  /// **'Cut contact'**
  String get disconnectedTag;

  /// No description provided for @deletedTag.
  ///
  /// In en, this message translates to:
  /// **'Deleted account'**
  String get deletedTag;

  /// No description provided for @addGuest.
  ///
  /// In en, this message translates to:
  /// **'Add a person'**
  String get addGuest;

  /// No description provided for @guestName.
  ///
  /// In en, this message translates to:
  /// **'Their name'**
  String get guestName;

  /// No description provided for @inviteToGroup.
  ///
  /// In en, this message translates to:
  /// **'Invite someone'**
  String get inviteToGroup;

  /// No description provided for @linkGuest.
  ///
  /// In en, this message translates to:
  /// **'Invite them to take over this name'**
  String get linkGuest;

  /// No description provided for @makeAdmin.
  ///
  /// In en, this message translates to:
  /// **'Make admin'**
  String get makeAdmin;

  /// No description provided for @makeMember.
  ///
  /// In en, this message translates to:
  /// **'Make member'**
  String get makeMember;

  /// No description provided for @makeOwner.
  ///
  /// In en, this message translates to:
  /// **'Make owner'**
  String get makeOwner;

  /// No description provided for @removeMember.
  ///
  /// In en, this message translates to:
  /// **'Remove from group'**
  String get removeMember;

  /// No description provided for @removeMemberBody.
  ///
  /// In en, this message translates to:
  /// **'They can add nothing more. What they owe or are owed stays.'**
  String get removeMemberBody;

  /// No description provided for @leaveGroup.
  ///
  /// In en, this message translates to:
  /// **'Leave group'**
  String get leaveGroup;

  /// No description provided for @leaveGroupBody.
  ///
  /// In en, this message translates to:
  /// **'You can add nothing more. What you owe or are owed stays, and you can still settle it.'**
  String get leaveGroupBody;

  /// No description provided for @closeGroup.
  ///
  /// In en, this message translates to:
  /// **'Close group'**
  String get closeGroup;

  /// No description provided for @closeGroupBody.
  ///
  /// In en, this message translates to:
  /// **'No new bills or people. It finishes when everything is settled. This can’t be undone.'**
  String get closeGroupBody;

  /// No description provided for @cutContact.
  ///
  /// In en, this message translates to:
  /// **'Cut contact with this group'**
  String get cutContact;

  /// No description provided for @cutContactBody.
  ///
  /// In en, this message translates to:
  /// **'You stop seeing the group and can’t return. Amounts you owe or are owed stay in the others’ records. This can’t be undone.'**
  String get cutContactBody;

  /// No description provided for @stateClosing.
  ///
  /// In en, this message translates to:
  /// **'Closing: settle what is left'**
  String get stateClosing;

  /// No description provided for @stateFinalized.
  ///
  /// In en, this message translates to:
  /// **'Closed and settled'**
  String get stateFinalized;

  /// No description provided for @stateFrozen.
  ///
  /// In en, this message translates to:
  /// **'Frozen: nobody can act. Amounts are not settled.'**
  String get stateFrozen;

  /// No description provided for @youLeft.
  ///
  /// In en, this message translates to:
  /// **'You left this group. You see only what concerns you.'**
  String get youLeft;

  /// No description provided for @copySummary.
  ///
  /// In en, this message translates to:
  /// **'Copy settlement summary'**
  String get copySummary;

  /// No description provided for @summaryCopied.
  ///
  /// In en, this message translates to:
  /// **'Summary copied.'**
  String get summaryCopied;

  /// No description provided for @showAmountsToCopy.
  ///
  /// In en, this message translates to:
  /// **'Show amounts to copy the summary.'**
  String get showAmountsToCopy;

  /// No description provided for @summaryTitle.
  ///
  /// In en, this message translates to:
  /// **'{group}: ways to settle (suggestions, nothing paid yet)'**
  String summaryTitle(String group);

  /// No description provided for @summaryLine.
  ///
  /// In en, this message translates to:
  /// **'{from} pays {to} {amount}'**
  String summaryLine(String from, String to, String amount);

  /// No description provided for @summaryNone.
  ///
  /// In en, this message translates to:
  /// **'{group}: nothing confirmed is owed.'**
  String summaryNone(String group);

  /// No description provided for @groupTransferFirst.
  ///
  /// In en, this message translates to:
  /// **'Make someone else the owner before you leave.'**
  String get groupTransferFirst;

  /// No description provided for @groupFormerProtected.
  ///
  /// In en, this message translates to:
  /// **'This would add to what someone who left owes, so it isn’t allowed.'**
  String get groupFormerProtected;

  /// No description provided for @groupForbidden.
  ///
  /// In en, this message translates to:
  /// **'You aren’t allowed to do that in this group.'**
  String get groupForbidden;

  /// No description provided for @groupClosedForThis.
  ///
  /// In en, this message translates to:
  /// **'The group is closed to that.'**
  String get groupClosedForThis;

  /// No description provided for @groupTooMuch.
  ///
  /// In en, this message translates to:
  /// **'That is more than can be recorded now. Waiting and disputed amounts count.'**
  String get groupTooMuch;

  /// No description provided for @chooseSomeone.
  ///
  /// In en, this message translates to:
  /// **'Choose who shares it.'**
  String get chooseSomeone;

  /// No description provided for @previewTitle.
  ///
  /// In en, this message translates to:
  /// **'Check the change'**
  String get previewTitle;

  /// No description provided for @previewBody.
  ///
  /// In en, this message translates to:
  /// **'This is what changes for each person.'**
  String get previewBody;

  /// No description provided for @previewBefore.
  ///
  /// In en, this message translates to:
  /// **'Before'**
  String get previewBefore;

  /// No description provided for @previewAfter.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get previewAfter;

  /// No description provided for @previewNoChange.
  ///
  /// In en, this message translates to:
  /// **'Nobody’s balance changes.'**
  String get previewNoChange;

  /// No description provided for @previewUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Balances are worked out again for everyone on the bill. You left the group, so they can’t be shown here.'**
  String get previewUnavailable;

  /// No description provided for @previewWaiting.
  ///
  /// In en, this message translates to:
  /// **'A waiting payment that no longer fits can’t be confirmed afterwards.'**
  String get previewWaiting;

  /// No description provided for @previewPaymentsStay.
  ///
  /// In en, this message translates to:
  /// **'Payments already made stay as they are. Nobody is told automatically yet.'**
  String get previewPaymentsStay;

  /// No description provided for @sendCorrection.
  ///
  /// In en, this message translates to:
  /// **'Send change'**
  String get sendCorrection;

  /// No description provided for @carryOn.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get carryOn;

  /// No description provided for @closeNothingOpen.
  ///
  /// In en, this message translates to:
  /// **'Nothing is open.'**
  String get closeNothingOpen;

  /// No description provided for @closeOpenBalances.
  ///
  /// In en, this message translates to:
  /// **'Not settled'**
  String get closeOpenBalances;

  /// No description provided for @closeOpenPayments.
  ///
  /// In en, this message translates to:
  /// **'Open payments'**
  String get closeOpenPayments;

  /// No description provided for @closeForGood.
  ///
  /// In en, this message translates to:
  /// **'Close for good?'**
  String get closeForGood;

  /// No description provided for @closeForGoodBody.
  ///
  /// In en, this message translates to:
  /// **'A closed group can’t be opened again.'**
  String get closeForGoodBody;

  /// No description provided for @groupHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get groupHistory;

  /// No description provided for @historyNeedsConnection.
  ///
  /// In en, this message translates to:
  /// **'History needs a connection. Try again when you’re online.'**
  String get historyNeedsConnection;

  /// No description provided for @csvYourShare.
  ///
  /// In en, this message translates to:
  /// **'Your share'**
  String get csvYourShare;

  /// No description provided for @hCreate.
  ///
  /// In en, this message translates to:
  /// **'Group created'**
  String get hCreate;

  /// No description provided for @hAddGuest.
  ///
  /// In en, this message translates to:
  /// **'Person added without an account'**
  String get hAddGuest;

  /// No description provided for @hInvite.
  ///
  /// In en, this message translates to:
  /// **'Invitation made'**
  String get hInvite;

  /// No description provided for @hRedeem.
  ///
  /// In en, this message translates to:
  /// **'Someone asked to join'**
  String get hRedeem;

  /// No description provided for @hRefuseJoin.
  ///
  /// In en, this message translates to:
  /// **'Request to join refused'**
  String get hRefuseJoin;

  /// No description provided for @hRevokeInvite.
  ///
  /// In en, this message translates to:
  /// **'Invitation cancelled'**
  String get hRevokeInvite;

  /// No description provided for @hJoin.
  ///
  /// In en, this message translates to:
  /// **'Person joined'**
  String get hJoin;

  /// No description provided for @hBill.
  ///
  /// In en, this message translates to:
  /// **'Bill added'**
  String get hBill;

  /// No description provided for @hCorrect.
  ///
  /// In en, this message translates to:
  /// **'Bill edited'**
  String get hCorrect;

  /// No description provided for @hVoid.
  ///
  /// In en, this message translates to:
  /// **'Bill removed'**
  String get hVoid;

  /// No description provided for @hDispute.
  ///
  /// In en, this message translates to:
  /// **'Disputed'**
  String get hDispute;

  /// No description provided for @hWithdrawDispute.
  ///
  /// In en, this message translates to:
  /// **'Dispute withdrawn'**
  String get hWithdrawDispute;

  /// No description provided for @hPay.
  ///
  /// In en, this message translates to:
  /// **'Payment recorded'**
  String get hPay;

  /// No description provided for @hConfirm.
  ///
  /// In en, this message translates to:
  /// **'Payment confirmed'**
  String get hConfirm;

  /// No description provided for @hReject.
  ///
  /// In en, this message translates to:
  /// **'Payment rejected'**
  String get hReject;

  /// No description provided for @hCancel.
  ///
  /// In en, this message translates to:
  /// **'Payment cancelled'**
  String get hCancel;

  /// No description provided for @hAcknowledge.
  ///
  /// In en, this message translates to:
  /// **'Payment noted by an admin'**
  String get hAcknowledge;

  /// No description provided for @hWithdrawAck.
  ///
  /// In en, this message translates to:
  /// **'Admin’s note withdrawn'**
  String get hWithdrawAck;

  /// No description provided for @hReverse.
  ///
  /// In en, this message translates to:
  /// **'Reversal of a payment asked or agreed'**
  String get hReverse;

  /// No description provided for @hNotPaid.
  ///
  /// In en, this message translates to:
  /// **'Marked as not paid'**
  String get hNotPaid;

  /// No description provided for @hElsewhere.
  ///
  /// In en, this message translates to:
  /// **'Marked as settled another way'**
  String get hElsewhere;

  /// No description provided for @hLeave.
  ///
  /// In en, this message translates to:
  /// **'Person left'**
  String get hLeave;

  /// No description provided for @hDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Person cut contact'**
  String get hDisconnect;

  /// No description provided for @hRemove.
  ///
  /// In en, this message translates to:
  /// **'Person removed'**
  String get hRemove;

  /// No description provided for @hMakeAdmin.
  ///
  /// In en, this message translates to:
  /// **'Made an admin'**
  String get hMakeAdmin;

  /// No description provided for @hMakeMember.
  ///
  /// In en, this message translates to:
  /// **'Made an ordinary member'**
  String get hMakeMember;

  /// No description provided for @hMakeOwner.
  ///
  /// In en, this message translates to:
  /// **'Ownership passed'**
  String get hMakeOwner;

  /// No description provided for @hClose.
  ///
  /// In en, this message translates to:
  /// **'Group closing'**
  String get hClose;

  /// No description provided for @hDeleted.
  ///
  /// In en, this message translates to:
  /// **'Account deleted'**
  String get hDeleted;

  /// No description provided for @hOther.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get hOther;

  /// No description provided for @closeOpenDisputes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 bill is disputed} other{{count} bills are disputed}}'**
  String closeOpenDisputes(int count);

  /// No description provided for @byName.
  ///
  /// In en, this message translates to:
  /// **'By {name}'**
  String byName(String name);

  /// No description provided for @groupReportNote.
  ///
  /// In en, this message translates to:
  /// **'Group bills count once added. Payments count once confirmed or noted by an admin. Disputed amounts are shown separately.'**
  String get groupReportNote;

  /// No description provided for @localAndShared.
  ///
  /// In en, this message translates to:
  /// **'Groups on this phone and groups shared with others'**
  String get localAndShared;

  /// No description provided for @renameGroup.
  ///
  /// In en, this message translates to:
  /// **'Rename group'**
  String get renameGroup;

  /// No description provided for @blockMemberBody.
  ///
  /// In en, this message translates to:
  /// **'Their invitations are no longer accepted and their notes on bills stay hidden until you open them. You can still share bills and payments. They are not told.'**
  String get blockMemberBody;

  /// No description provided for @blockedTag.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get blockedTag;

  /// No description provided for @showNote.
  ///
  /// In en, this message translates to:
  /// **'Show note'**
  String get showNote;

  /// No description provided for @fromCorrection.
  ///
  /// In en, this message translates to:
  /// **'From an edit'**
  String get fromCorrection;

  /// No description provided for @hRename.
  ///
  /// In en, this message translates to:
  /// **'Renamed the group'**
  String get hRename;

  /// No description provided for @bothWays.
  ///
  /// In en, this message translates to:
  /// **'Owes you {toYou} · you owe {fromYou}'**
  String bothWays(String toYou, String fromYou);

  /// No description provided for @entryCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No entries yet} =1{1 entry} other{{count} entries}}'**
  String entryCount(int count);

  /// No description provided for @overallOwesYou.
  ///
  /// In en, this message translates to:
  /// **'Overall, {name} owes you'**
  String overallOwesYou(String name);

  /// No description provided for @overallYouOwe.
  ///
  /// In en, this message translates to:
  /// **'Overall, you owe {name}'**
  String overallYouOwe(String name);

  /// No description provided for @nothingEitherWay.
  ///
  /// In en, this message translates to:
  /// **'Nothing to pay either way'**
  String get nothingEitherWay;

  /// No description provided for @addForPerson.
  ///
  /// In en, this message translates to:
  /// **'Add entry'**
  String get addForPerson;

  /// No description provided for @removePerson.
  ///
  /// In en, this message translates to:
  /// **'Remove person'**
  String get removePerson;

  /// No description provided for @sharedLoans.
  ///
  /// In en, this message translates to:
  /// **'Shared loans'**
  String get sharedLoans;

  /// No description provided for @owesYouName.
  ///
  /// In en, this message translates to:
  /// **'{name} owes you'**
  String owesYouName(String name);

  /// No description provided for @youOweName.
  ///
  /// In en, this message translates to:
  /// **'You owe {name}'**
  String youOweName(String name);

  /// No description provided for @loanByYou.
  ///
  /// In en, this message translates to:
  /// **'You lent'**
  String get loanByYou;

  /// No description provided for @loanByThem.
  ///
  /// In en, this message translates to:
  /// **'They lent'**
  String get loanByThem;

  /// No description provided for @kindLent.
  ///
  /// In en, this message translates to:
  /// **'Lent'**
  String get kindLent;

  /// No description provided for @kindPaidBack.
  ///
  /// In en, this message translates to:
  /// **'Paid back'**
  String get kindPaidBack;

  /// No description provided for @recordedAt.
  ///
  /// In en, this message translates to:
  /// **'Recorded {when}'**
  String recordedAt(String when);

  /// No description provided for @timeLabel.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get timeLabel;

  /// No description provided for @timeNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not recorded'**
  String get timeNotSet;

  /// No description provided for @linkPerson.
  ///
  /// In en, this message translates to:
  /// **'Link {name} in the app'**
  String linkPerson(String name);

  /// No description provided for @linkBody.
  ///
  /// In en, this message translates to:
  /// **'New money you lend or borrow with them is then sent to them to approve. What you recorded before stays private to you.'**
  String get linkBody;

  /// No description provided for @linkGiveCode.
  ///
  /// In en, this message translates to:
  /// **'Give them a code'**
  String get linkGiveCode;

  /// No description provided for @linkEnterCode.
  ///
  /// In en, this message translates to:
  /// **'Enter their code'**
  String get linkEnterCode;

  /// No description provided for @linkThisIs.
  ///
  /// In en, this message translates to:
  /// **'This is {name}'**
  String linkThisIs(String name);

  /// No description provided for @linkWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for them to enter your code'**
  String get linkWaiting;

  /// No description provided for @linkNewCode.
  ///
  /// In en, this message translates to:
  /// **'Make a new code'**
  String get linkNewCode;

  /// No description provided for @linkedHeading.
  ///
  /// In en, this message translates to:
  /// **'Shared with them'**
  String get linkedHeading;

  /// No description provided for @linkedOpen.
  ///
  /// In en, this message translates to:
  /// **'Open shared entries'**
  String get linkedOpen;

  /// No description provided for @unlinkPerson.
  ///
  /// In en, this message translates to:
  /// **'Unlink'**
  String get unlinkPerson;

  /// No description provided for @linkedInApp.
  ///
  /// In en, this message translates to:
  /// **'Linked in the app'**
  String get linkedInApp;

  /// No description provided for @willAsk.
  ///
  /// In en, this message translates to:
  /// **'{name} will be asked to approve this'**
  String willAsk(String name);

  /// No description provided for @willAskBody.
  ///
  /// In en, this message translates to:
  /// **'It counts once they approve. It has no due date or reminder.'**
  String get willAskBody;

  /// No description provided for @linkCodeBody.
  ///
  /// In en, this message translates to:
  /// **'Give this code to one person. It works once, for 24 hours. They are linked as soon as they enter it and confirm your name.'**
  String get linkCodeBody;

  /// No description provided for @sixDigitCode.
  ///
  /// In en, this message translates to:
  /// **'6-digit code'**
  String get sixDigitCode;

  /// No description provided for @checkCode.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get checkCode;

  /// No description provided for @linkWith.
  ///
  /// In en, this message translates to:
  /// **'Link with {name}?'**
  String linkWith(String name);

  /// No description provided for @linkConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Only say yes if you know them. New money either of you records with the other is sent for approval.'**
  String get linkConfirmBody;

  /// No description provided for @yesLink.
  ///
  /// In en, this message translates to:
  /// **'Yes, link'**
  String get yesLink;

  /// No description provided for @noSharedYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing shared yet. New entries you add here are sent to them to approve.'**
  String get noSharedYet;

  /// No description provided for @recordPaidBack.
  ///
  /// In en, this message translates to:
  /// **'Record money paid back'**
  String get recordPaidBack;

  /// No description provided for @unlinkAsk.
  ///
  /// In en, this message translates to:
  /// **'Unlink {name}?'**
  String unlinkAsk(String name);

  /// No description provided for @unlinkBody.
  ///
  /// In en, this message translates to:
  /// **'Shared entries are no longer shown under this name. The shared account itself stays for both of you.'**
  String get unlinkBody;

  /// No description provided for @blockOrDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Block or disconnect'**
  String get blockOrDisconnect;

  /// No description provided for @newMember.
  ///
  /// In en, this message translates to:
  /// **'New member'**
  String get newMember;

  /// No description provided for @newMemberName.
  ///
  /// In en, this message translates to:
  /// **'New member\'s name'**
  String get newMemberName;

  /// No description provided for @yourName.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get yourName;

  /// No description provided for @yourNameBody.
  ///
  /// In en, this message translates to:
  /// **'Shown to people you share with. Your email comes from Google and is changed there.'**
  String get yourNameBody;

  /// No description provided for @nameSaved.
  ///
  /// In en, this message translates to:
  /// **'Name saved'**
  String get nameSaved;

  /// No description provided for @setOffDone.
  ///
  /// In en, this message translates to:
  /// **'Set off'**
  String get setOffDone;

  /// No description provided for @allSetOff.
  ///
  /// In en, this message translates to:
  /// **'Cancelled out by money the other way'**
  String get allSetOff;

  /// No description provided for @setOffLabel.
  ///
  /// In en, this message translates to:
  /// **'Set off'**
  String get setOffLabel;

  /// No description provided for @setOffNote.
  ///
  /// In en, this message translates to:
  /// **'Money going both ways is set off, so only the difference is owed.'**
  String get setOffNote;

  /// No description provided for @paysYouBack.
  ///
  /// In en, this message translates to:
  /// **'{name} paid you back'**
  String paysYouBack(String name);

  /// No description provided for @youPayBack.
  ///
  /// In en, this message translates to:
  /// **'You paid {name} back'**
  String youPayBack(String name);

  /// No description provided for @stillOwed.
  ///
  /// In en, this message translates to:
  /// **'Still owed: {amount}'**
  String stillOwed(String amount);

  /// No description provided for @newGroupChoice.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get newGroupChoice;

  /// No description provided for @totalEven.
  ///
  /// In en, this message translates to:
  /// **'Overall, nothing either way'**
  String get totalEven;

  /// No description provided for @totalToYou.
  ///
  /// In en, this message translates to:
  /// **'Overall, coming to you'**
  String get totalToYou;

  /// No description provided for @totalFromYou.
  ///
  /// In en, this message translates to:
  /// **'Overall, going from you'**
  String get totalFromYou;

  /// No description provided for @renamePerson.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get renamePerson;

  /// No description provided for @linkedTag.
  ///
  /// In en, this message translates to:
  /// **'Linked'**
  String get linkedTag;

  /// No description provided for @linkedNames.
  ///
  /// In en, this message translates to:
  /// **'Linked with you: {names}'**
  String linkedNames(String names);

  /// No description provided for @shareGroupBody.
  ///
  /// In en, this message translates to:
  /// **'Share this group so it shows in their app.'**
  String get shareGroupBody;

  /// No description provided for @shareGroup.
  ///
  /// In en, this message translates to:
  /// **'Share group'**
  String get shareGroup;

  /// No description provided for @shareGroupAsk.
  ///
  /// In en, this message translates to:
  /// **'Share this group?'**
  String get shareGroupAsk;

  /// No description provided for @shareGroupAskBody.
  ///
  /// In en, this message translates to:
  /// **'{names} will see its bills and payments, and they are saved online. Payments someone else received wait until that person confirms them. A copy of this group stays under deleted items on this phone.'**
  String shareGroupAskBody(String names);

  /// No description provided for @willShare.
  ///
  /// In en, this message translates to:
  /// **'{names} will see this group in their app.'**
  String willShare(String names);

  /// No description provided for @shareFailed.
  ///
  /// In en, this message translates to:
  /// **'Not everything was shared. Open the group and try again.'**
  String get shareFailed;

  /// No description provided for @cantMove.
  ///
  /// In en, this message translates to:
  /// **'A payment here is more than what is owed now, after an edit. Remove that payment, then share the group.'**
  String get cantMove;

  /// No description provided for @groupUnsettled.
  ///
  /// In en, this message translates to:
  /// **'Settle what you owe or are owed here first.'**
  String get groupUnsettled;

  /// No description provided for @deleteShared.
  ///
  /// In en, this message translates to:
  /// **'Delete group'**
  String get deleteShared;

  /// No description provided for @deleteSharedAsk.
  ///
  /// In en, this message translates to:
  /// **'Delete this group?'**
  String get deleteSharedAsk;

  /// No description provided for @deleteSharedBody.
  ///
  /// In en, this message translates to:
  /// **'It is removed from your list. Others who joined keep it, and it comes back if something new happens in it.'**
  String get deleteSharedBody;

  /// No description provided for @shareWithName.
  ///
  /// In en, this message translates to:
  /// **'Share with {name}'**
  String shareWithName(String name);

  /// No description provided for @yourPeople.
  ///
  /// In en, this message translates to:
  /// **'Your people'**
  String get yourPeople;

  /// No description provided for @addWithCode.
  ///
  /// In en, this message translates to:
  /// **'Or add with a code'**
  String get addWithCode;

  /// No description provided for @cloudTitle.
  ///
  /// In en, this message translates to:
  /// **'Online backup'**
  String get cloudTitle;

  /// No description provided for @cloudBody.
  ///
  /// In en, this message translates to:
  /// **'Your records are saved online when there is internet.'**
  String get cloudBody;

  /// No description provided for @cloudDone.
  ///
  /// In en, this message translates to:
  /// **'Your records are saved online.'**
  String get cloudDone;

  /// No description provided for @cloudOffline.
  ///
  /// In en, this message translates to:
  /// **'Waiting for internet. Everything is kept on this phone and saved online later.'**
  String get cloudOffline;

  /// No description provided for @cloudNewer.
  ///
  /// In en, this message translates to:
  /// **'The online copy was made by a newer version. Update the app to bring it here.'**
  String get cloudNewer;

  /// No description provided for @cloudLarge.
  ///
  /// In en, this message translates to:
  /// **'There are too many records to save online. They are still on this phone.'**
  String get cloudLarge;

  /// No description provided for @cloudFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save online just now. It will be tried again.'**
  String get cloudFailed;

  /// No description provided for @moveTitle.
  ///
  /// In en, this message translates to:
  /// **'Records already on this phone'**
  String get moveTitle;

  /// No description provided for @moveBody.
  ///
  /// In en, this message translates to:
  /// **'Move them into this account? They will be saved online and shown only when this account is signed in. If you keep them for guest use, you\'ll see them after signing out.'**
  String get moveBody;

  /// No description provided for @moveRecords.
  ///
  /// In en, this message translates to:
  /// **'Move into this account'**
  String get moveRecords;

  /// No description provided for @keepRecords.
  ///
  /// In en, this message translates to:
  /// **'Keep as guest records'**
  String get keepRecords;

  /// No description provided for @shareReport.
  ///
  /// In en, this message translates to:
  /// **'Share or save'**
  String get shareReport;

  /// No description provided for @sharePdf.
  ///
  /// In en, this message translates to:
  /// **'Share as PDF'**
  String get sharePdf;

  /// No description provided for @shareExcel.
  ///
  /// In en, this message translates to:
  /// **'Share as Excel'**
  String get shareExcel;

  /// No description provided for @savePdf.
  ///
  /// In en, this message translates to:
  /// **'Save PDF to this phone'**
  String get savePdf;

  /// No description provided for @saveExcel.
  ///
  /// In en, this message translates to:
  /// **'Save Excel to this phone'**
  String get saveExcel;

  /// No description provided for @updateTitle.
  ///
  /// In en, this message translates to:
  /// **'Update available: {version}'**
  String updateTitle(String version);

  /// No description provided for @updateBody.
  ///
  /// In en, this message translates to:
  /// **'Your records stay as they are. Android may ask you to confirm the install.'**
  String get updateBody;

  /// No description provided for @updateNow.
  ///
  /// In en, this message translates to:
  /// **'Download and update'**
  String get updateNow;

  /// No description provided for @updateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading. You can use other apps; come back here to install.'**
  String get updateDownloading;

  /// No description provided for @updatePermission.
  ///
  /// In en, this message translates to:
  /// **'Allow Samvahi to install updates on the screen that opened, then come back. The install carries on by itself.'**
  String get updatePermission;

  /// No description provided for @updateInstall.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get updateInstall;

  /// No description provided for @updateOffline.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t download. Check the internet and try again.'**
  String get updateOffline;

  /// No description provided for @updateFailed.
  ///
  /// In en, this message translates to:
  /// **'The update couldn\'t be installed. Your app and records are unchanged.'**
  String get updateFailed;

  /// No description provided for @checkUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkUpdates;

  /// No description provided for @updateChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking'**
  String get updateChecking;

  /// No description provided for @updateNone.
  ///
  /// In en, this message translates to:
  /// **'You have the latest version'**
  String get updateNone;

  /// No description provided for @updatesReleaseOnly.
  ///
  /// In en, this message translates to:
  /// **'The released app updates itself. This one is installed from a computer.'**
  String get updatesReleaseOnly;

  /// No description provided for @settleWho.
  ///
  /// In en, this message translates to:
  /// **'Settle up: who pays'**
  String get settleWho;

  /// No description provided for @settleTo.
  ///
  /// In en, this message translates to:
  /// **'Pays to'**
  String get settleTo;

  /// No description provided for @settleNothing.
  ///
  /// In en, this message translates to:
  /// **'Settle up: nothing left to pay'**
  String get settleNothing;

  /// No description provided for @youSent.
  ///
  /// In en, this message translates to:
  /// **'You sent'**
  String get youSent;

  /// No description provided for @youReceived.
  ///
  /// In en, this message translates to:
  /// **'You received'**
  String get youReceived;

  /// No description provided for @sentTo.
  ///
  /// In en, this message translates to:
  /// **'You sent {name}'**
  String sentTo(String name);

  /// No description provided for @receivedFrom.
  ///
  /// In en, this message translates to:
  /// **'You received from {name}'**
  String receivedFrom(String name);

  /// No description provided for @addNumber.
  ///
  /// In en, this message translates to:
  /// **'Add another number'**
  String get addNumber;

  /// No description provided for @takeAway.
  ///
  /// In en, this message translates to:
  /// **'Take a number away'**
  String get takeAway;

  /// No description provided for @waitingHeading.
  ///
  /// In en, this message translates to:
  /// **'Waiting for you'**
  String get waitingHeading;

  /// No description provided for @openIt.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openIt;

  /// No description provided for @remindName.
  ///
  /// In en, this message translates to:
  /// **'Remind {name}'**
  String remindName(String name);

  /// No description provided for @reminderSent.
  ///
  /// In en, this message translates to:
  /// **'Reminder sent'**
  String get reminderSent;

  /// No description provided for @reminderSoon.
  ///
  /// In en, this message translates to:
  /// **'A reminder was sent a little while ago. Try again later.'**
  String get reminderSoon;

  /// No description provided for @reminderNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing is waiting for them.'**
  String get reminderNothing;

  /// No description provided for @qrCode.
  ///
  /// In en, this message translates to:
  /// **'QR code'**
  String get qrCode;

  /// No description provided for @scanQr.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code'**
  String get scanQr;

  /// No description provided for @notThatQr.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t the right Samvahi QR code.'**
  String get notThatQr;

  /// No description provided for @scanFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the scanner. Type the code instead.'**
  String get scanFailed;

  /// No description provided for @groupCodeBody.
  ///
  /// In en, this message translates to:
  /// **'Show this to everyone who is joining. It works for 24 hours, and you approve each person before they see anything.'**
  String get groupCodeBody;

  /// No description provided for @cloudConflict.
  ///
  /// In en, this message translates to:
  /// **'This phone\'s records and the online copy don\'t fit together, so neither was changed. Make a backup file, then check the latest entries on both phones.'**
  String get cloudConflict;

  /// No description provided for @cloudSavedAt.
  ///
  /// In en, this message translates to:
  /// **'Last saved online: {when}.'**
  String cloudSavedAt(String when);

  /// No description provided for @cloudNearFull.
  ///
  /// In en, this message translates to:
  /// **'The online copy is nearly full. Keep backup files too.'**
  String get cloudNearFull;

  /// No description provided for @opensInBrowser.
  ///
  /// In en, this message translates to:
  /// **'Opens in your browser'**
  String get opensInBrowser;

  /// No description provided for @deleteAccountPage.
  ///
  /// In en, this message translates to:
  /// **'How to delete your account'**
  String get deleteAccountPage;

  /// No description provided for @pageNotOpened.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the page. It is at {address}'**
  String pageNotOpened(String address);

  /// No description provided for @termsBody.
  ///
  /// In en, this message translates to:
  /// **'Samvahi keeps a record of money between people. It never moves, holds or lends money. A record here is not a contract or proof of payment.\n\nYou must be 18 or older. Record only what is true, about people you really deal with.\n\nWhat you record in a shared account or group is seen by the people in it.\n\nSamvahi is free and provided as it is. It may have faults or be unavailable, so keep your own backups of anything important.\n\nYou can stop using it at any time, and you can delete your account.\n\nContact: samvahi48@gmail.com'**
  String get termsBody;

  /// No description provided for @takenOffTheirs.
  ///
  /// In en, this message translates to:
  /// **'Taken off what {name} owes you.'**
  String takenOffTheirs(String name);

  /// No description provided for @takenOffYours.
  ///
  /// In en, this message translates to:
  /// **'Taken off what you owe {name}.'**
  String takenOffYours(String name);
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
