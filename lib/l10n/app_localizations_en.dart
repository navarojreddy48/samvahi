// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Samvahi';

  @override
  String get tagline => 'We don\'t move your money. We help you manage it.';

  @override
  String get loading => 'Loading';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get done => 'Done';

  @override
  String get clear => 'Clear';

  @override
  String get remove => 'Remove';

  @override
  String get removed => 'Removed';

  @override
  String get undo => 'Undo';

  @override
  String get undoFailed => 'That couldn\'t be undone.';

  @override
  String get justSaved => 'Saved';

  @override
  String get justDeleted => 'Deleted';

  @override
  String get justRemoved => 'Removed';

  @override
  String get searchPeople => 'Search people';

  @override
  String get sortOpen => 'Open first';

  @override
  String get sortName => 'Name';

  @override
  String get sortAmount => 'Amount';

  @override
  String get hideSettled => 'Hide settled';

  @override
  String settledHidden(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count settled people hidden',
      one: '1 settled person hidden',
    );
    return '$_temp0';
  }

  @override
  String get noPersonMatch => 'No one matches';

  @override
  String get delete => 'Delete';

  @override
  String get edit => 'Edit';

  @override
  String get create => 'Create';

  @override
  String get correct => 'Edit';

  @override
  String get corrected => 'Edited';

  @override
  String get replace => 'Replace';

  @override
  String get restore => 'Restore';

  @override
  String get goBack => 'Go back';

  @override
  String get keepIt => 'Keep it';

  @override
  String get tryAgain => 'Try again';

  @override
  String get continueLabel => 'Continue';

  @override
  String get moreOptions => 'More options';

  @override
  String get add => 'Add';

  @override
  String get settings => 'Settings';

  @override
  String get home => 'Home';

  @override
  String get people => 'People';

  @override
  String get groups => 'Groups';

  @override
  String get activity => 'Activity';

  @override
  String get history => 'History';

  @override
  String get you => 'You';

  @override
  String get now => 'Now';

  @override
  String get after => 'After';

  @override
  String get date => 'Date';

  @override
  String get amount => 'Amount';

  @override
  String get amountHidden => 'Amount hidden';

  @override
  String get amountKeep => 'The amount is hidden. Leave this empty to keep it, or type a new one.';

  @override
  String get hideAmounts => 'Hide amounts';

  @override
  String get showAmounts => 'Show amounts';

  @override
  String get labelPrivate => 'Private';

  @override
  String get labelLocal => 'Local';

  @override
  String get labelMine => 'Recorded by you';

  @override
  String get labelDeleted => 'Deleted';

  @override
  String get notYet => 'Not in this version';

  @override
  String get cantShow => 'This can\'t be shown';

  @override
  String get cantShowBody => 'Your records haven\'t changed. Close the app and open it again.';

  @override
  String get notHere => 'Not here any more';

  @override
  String get notHereBody => 'This entry was deleted for good, or belongs to a group you deleted.';

  @override
  String get notSaved => 'Not saved';

  @override
  String upTo(String limit) {
    return 'Up to $limit';
  }

  @override
  String get errAmountInvalid => 'Enter an amount in rupees, such as 2,000 or 125.75.';

  @override
  String get errAmountSmall => 'The amount must be more than zero.';

  @override
  String errAmountLarge(String limit) {
    return 'One entry can be at most $limit.';
  }

  @override
  String get errTotalLarge => 'The total would be larger than the app can hold.';

  @override
  String get errNothingOwed => 'Nothing is owed in this direction, so there\'s nothing to record.';

  @override
  String errMoreThanOwed(String limit) {
    return 'That\'s more than is still owed. The most you can record is $limit.';
  }

  @override
  String errBelowRepaid(String limit) {
    return 'The amount can\'t be less than what was already paid back, $limit. Edit or remove a repayment first.';
  }

  @override
  String get errSplitSmall => 'This amount is too small to split between so many people.';

  @override
  String get errFutureDate => 'Choose today or an earlier date.';

  @override
  String get errDueBefore => 'The due date can\'t be before the date of the entry.';

  @override
  String get errRequired => 'Fill this in.';

  @override
  String get errTooLong => 'This is too long.';

  @override
  String get errChoosePeople => 'Choose at least one person.';

  @override
  String get errSamePerson => 'Choose two different people.';

  @override
  String get errDuplicateName => 'That name is already in this group. Add something to tell them apart.';

  @override
  String get errOutdated => 'This entry changed after you opened it. Go back and open it again.';

  @override
  String get errNotFound => 'This entry can\'t be changed any more. Go back and check it.';

  @override
  String get errStorage => 'This couldn\'t be saved. Nothing was changed.';

  @override
  String get continueGuest => 'Continue as guest';

  @override
  String get welcomeChoice =>
      'Signing in shares your name, email and picture with Google and our server, and saves your records online; you confirm you are 18 or over. Guest records stay on this phone.';

  @override
  String get welcomeTitle => 'Know what\'s yours, what\'s theirs, and what\'s still open.';

  @override
  String get welcomeBody => 'Keep track of money between you and people you know. This app never moves money.';

  @override
  String get privateByDefault => 'Private by default';

  @override
  String get privateByDefaultBody => 'Kept on your phone.';

  @override
  String get worksOffline => 'Works offline';

  @override
  String get worksOfflineBody => 'No account needed.';

  @override
  String get getStarted => 'Get started';

  @override
  String get ageTitle => 'Before you start';

  @override
  String get ageBody => 'This app is for people aged 18 or over.';

  @override
  String get ageNote => 'We don\'t ask for your date of birth. Your answer is saved only on this phone.';

  @override
  String get over18 => 'I\'m 18 or over';

  @override
  String get under18 => 'I\'m under 18';

  @override
  String get under18Title => 'This app is for adults';

  @override
  String get under18Body => 'You can\'t use it yet. Nothing about you was saved.';

  @override
  String get closeApp => 'Close the app';

  @override
  String get whereTitle => 'Where your records live';

  @override
  String get wherePrivate => 'Private';

  @override
  String get wherePrivateBody =>
      'Money you lent or borrowed. Saved online for your account when signed in; others see it only if you have linked them.';

  @override
  String get whereLocal => 'Local groups';

  @override
  String get whereLocalBody =>
      'Groups you track by yourself. Saved online for your account when signed in; nobody else sees them.';

  @override
  String get whereShared => 'Shared';

  @override
  String get whereSharedBody => 'Records you agree on with others. This comes in a later version.';

  @override
  String get whereSharedNow => 'Records you agree on with others. They need a Google sign-in.';

  @override
  String get onlyCopy => 'Your phone holds the only copy';

  @override
  String get onlyCopyBody => 'Make a backup, because we can\'t recover your records if the phone is lost.';

  @override
  String get whoCanOpen =>
      'Anyone who can open this app on this phone can see your records. You can add an app lock next.';

  @override
  String get lockSetupTitle => 'Lock the app?';

  @override
  String get lockSetupHead => 'Ask before opening';

  @override
  String get lockSetupBody => 'Use your fingerprint, face or phone PIN when you open the app.';

  @override
  String get lockLimit =>
      'The lock controls who can open the screens. It can\'t protect a phone that has been taken over by harmful software.';

  @override
  String get turnOn => 'Turn on';

  @override
  String get notNow => 'Not now';

  @override
  String get noScreenLock => 'Set a screen lock in your phone\'s settings first.';

  @override
  String get unlockReason => 'Unlock your records';

  @override
  String get unlock => 'Unlock';

  @override
  String get lockedTitle => 'Unlock to continue';

  @override
  String get lockedBody => 'Use your fingerprint, face or phone PIN.';

  @override
  String get stoppedTitle => 'The app has stopped';

  @override
  String get noEncryption => 'Encryption isn\'t available';

  @override
  String get noEncryptionBody => 'To protect your records, the app won\'t open them without it. Nothing was changed.';

  @override
  String get stoppedHelp =>
      'Install the latest version from the place you got the app, then open it again. Don\'t uninstall it first, because that would erase records on this phone.';

  @override
  String get recoveryTitle => 'We can\'t open your records';

  @override
  String get nothingDeleted => 'Nothing has been deleted';

  @override
  String get recoveryKey => 'The key that unlocks this file is missing. The file is still on your phone.';

  @override
  String get recoveryStorage =>
      'Your phone\'s key storage didn\'t answer. This can be temporary. The file is still on your phone.';

  @override
  String get recoveryMissing => 'The app can\'t find the file with your records. The app hasn\'t removed it.';

  @override
  String get recoveryDamaged => 'The file with your records is damaged. It\'s still on your phone.';

  @override
  String get recoveryKeyInvalid =>
      'What\'s stored as the key for this file can\'t be a key. The file is still on your phone.';

  @override
  String get recoveryUnreadable =>
      'The key on this phone doesn\'t open the file. Either the key is wrong or the file is damaged. We can\'t tell which. The file is still on your phone.';

  @override
  String get recoveryBusy => 'The file with your records is in use. Wait a moment, then try again. Nothing is lost.';

  @override
  String get recoveryFull =>
      'Your phone\'s storage is full. Free up some space, then try again. The file is still on your phone.';

  @override
  String get recoveryAccess =>
      'Android didn\'t let the app open the file. Restart your phone, then try again. The file is still on your phone.';

  @override
  String get recoveryIo =>
      'Your phone couldn\'t read or write the file. This can be temporary. Restart your phone, then try again.';

  @override
  String get recoveryUnknown =>
      'Something stopped the app from opening your records, and we can\'t tell what. The app hasn\'t removed anything. Try again first.';

  @override
  String get recoveryNewer =>
      'These records were made by a newer version of the app. Install the latest version to open them.';

  @override
  String get whatYouCanDo => 'What you can do';

  @override
  String get tryAgainBody => 'Sometimes this is temporary, for example after a phone update.';

  @override
  String get restoreBackup => 'Restore a backup';

  @override
  String get restoreNeeds => 'You need the backup file and its passphrase.';

  @override
  String get startEmpty => 'Start with an empty record';

  @override
  String get startEmptyBody => 'The locked file is kept. You confirm first.';

  @override
  String get startEmptyTitle => 'Start with an empty record?';

  @override
  String get startEmptyAsk =>
      'You\'ll see no records. The current file stays on this phone, but the app can\'t open it now.';

  @override
  String get startEmptyYes => 'Start empty';

  @override
  String get recoveryNote => 'We don\'t have a copy of your records or your key.';

  @override
  String get homeEmpty => 'Nothing here yet';

  @override
  String get homeEmptyBody => 'Start with something you remember: money you lent, borrowed, or split.';

  @override
  String get addDebt => 'Add money lent or borrowed';

  @override
  String get addDebtBody => 'Private, on this phone';

  @override
  String get splitBill => 'Split a bill';

  @override
  String get splitBillBody => 'With a group that only you keep';

  @override
  String get moneyWithOthers => 'Your money with others';

  @override
  String get comesToYou => 'Comes to you';

  @override
  String get goesFromYou => 'Goes from you';

  @override
  String get comingUp => 'Coming up';

  @override
  String get recent => 'Recent';

  @override
  String get seeAll => 'See all';

  @override
  String get backupDue => 'Your backup is getting old';

  @override
  String get backupDueBody => 'You\'ve changed records since then. If you lose this phone, those changes are gone.';

  @override
  String get youLent => 'You lent';

  @override
  String get youBorrowed => 'You borrowed';

  @override
  String get groupsOweYou => 'Groups owe you';

  @override
  String get youOweGroups => 'You owe groups';

  @override
  String get stillComing => 'Still to come back to you';

  @override
  String get stillGoing => 'Still to be paid by you';

  @override
  String get onlyUnpaid => 'Only what is still unpaid is counted.';

  @override
  String get onePerGroup => 'Each group counts once, with your balance in it.';

  @override
  String get nothingOpen => 'Nothing is open here.';

  @override
  String get whatHappened => 'What happened?';

  @override
  String get addLent => 'I lent or borrowed money';

  @override
  String get onlyISee => 'Only I will see this';

  @override
  String get addBill => 'A group bill';

  @override
  String get addBillBody => 'Pick the group, then who paid';

  @override
  String get whichGroup => 'Which group?';

  @override
  String get privateHeading => 'Private, only you see it';

  @override
  String get settledHeading => 'Settled';

  @override
  String get peopleEmpty => 'No one here yet';

  @override
  String get peopleEmptyBody => 'Add money you lent or borrowed. The other person isn\'t told.';

  @override
  String get peopleNote => 'A name here and the same name in a group are separate records. They\'re never combined.';

  @override
  String get deletedEntries => 'Deleted entries';

  @override
  String canBringBack(int count) {
    return '$count can be brought back';
  }

  @override
  String get paidBackFully => 'All paid back';

  @override
  String dueOn(String day) {
    return 'Due $day';
  }

  @override
  String wasDue(String day) {
    return 'Was due $day';
  }

  @override
  String get toYou => 'to you';

  @override
  String get fromYou => 'from you';

  @override
  String get settled => 'Settled';

  @override
  String get lentOrBorrowed => 'Lent or borrowed';

  @override
  String get editEntry => 'Edit entry';

  @override
  String get nobodyTold => 'Private. Nobody is told.';

  @override
  String get iSent => 'I sent';

  @override
  String get iReceived => 'I received';

  @override
  String get who => 'Who';

  @override
  String get whoHelp => 'A name or nickname only you will see';

  @override
  String get dueOptional => 'Due date (optional)';

  @override
  String get noteOptional => 'Note (optional)';

  @override
  String get duplicateTitle => 'Is this the same money?';

  @override
  String get duplicateBody => 'You already have a similar entry:';

  @override
  String get duplicateWhy =>
      'Same amount, same name, and at most three days apart. This check happens only on your phone.';

  @override
  String get saveAnyway => 'Save anyway';

  @override
  String lentOn(String day) {
    return 'I sent on $day';
  }

  @override
  String borrowedOn(String day) {
    return 'I received on $day';
  }

  @override
  String stillOwesYou(String name) {
    return '$name still owes you';
  }

  @override
  String youStillOwe(String name) {
    return 'You still owe $name';
  }

  @override
  String get allPaidBack => 'Everything was paid back';

  @override
  String get paidBack => 'Paid back';

  @override
  String get stillToCome => 'Still to come';

  @override
  String get stillToPay => 'Still to pay';

  @override
  String onlyYouRecorded(String name) {
    return 'Only you recorded this. $name hasn\'t seen or confirmed it.';
  }

  @override
  String get recordRepayment => 'Record repayment';

  @override
  String get noDueDate => 'No due date';

  @override
  String get noReminder => 'No reminder. Tap to add one';

  @override
  String reminderOn(String day, String time) {
    return 'Reminder on $day, $time';
  }

  @override
  String paidYouBack(String name) {
    return '$name paid you back';
  }

  @override
  String youPaidBack(String name) {
    return 'You paid $name back';
  }

  @override
  String youLentTo(String name) {
    return 'You sent to $name';
  }

  @override
  String youBorrowedFrom(String name) {
    return 'You received from $name';
  }

  @override
  String get repaymentRemoved => 'Repayment removed';

  @override
  String get wasCorrected => 'Edited';

  @override
  String get stepDeleted => 'Deleted';

  @override
  String get stepBroughtBack => 'Brought back';

  @override
  String get stepEdited => 'Edited';

  @override
  String get stepRepaymentEdited => 'Repayment edited';

  @override
  String get stepRemoved => 'Removed';

  @override
  String get stepAdded => 'Added';

  @override
  String before(String what) {
    return 'Before: $what';
  }

  @override
  String get editBody => 'Earlier versions stay in history';

  @override
  String get changeReminder => 'Change reminder';

  @override
  String get deleteBody => 'You can bring it back later';

  @override
  String get deleteForever => 'Delete permanently';

  @override
  String get cantUndo => 'Can\'t be undone';

  @override
  String get deleteAsk => 'Delete this entry?';

  @override
  String get deleteAskBody =>
      'It stops counting, and moves to \"Deleted entries\" in People. You can bring it back with its history.';

  @override
  String get deleteAskNote => 'To remove it completely, choose \"Delete permanently\" instead.';

  @override
  String get foreverAsk => 'Delete this for good?';

  @override
  String get foreverBody =>
      'This removes the entry, its earlier versions and its reminder from this phone. You can\'t undo it.';

  @override
  String get copiesRemain => 'Copies may remain';

  @override
  String get copiesRemainBody => 'Backups and safety backups you already made may still contain it.';

  @override
  String deletedOn(String day) {
    return 'Deleted on $day';
  }

  @override
  String get notCounted => 'Not counted anywhere';

  @override
  String get deletedBody =>
      'You deleted this entry. Its history is still on this phone until you delete it permanently.';

  @override
  String get bringBack => 'Bring it back';

  @override
  String get broughtBack => 'Brought back';

  @override
  String get nothingDeletedHere => 'Nothing deleted';

  @override
  String get deletedNote =>
      'Deleted entries don\'t count in any amount. They stay on this phone until you bring them back or delete them permanently.';

  @override
  String get fullAmount => 'Everything was paid back';

  @override
  String get editRepayment => 'Edit a repayment';

  @override
  String get removeRepayment => 'Remove this repayment';

  @override
  String get removeRepaymentAsk => 'Remove this repayment?';

  @override
  String get removeRepaymentBody => 'The amount counts as owed again. The history shows that it was removed.';

  @override
  String get remindMe => 'Remind me';

  @override
  String get reminderDay => 'Day';

  @override
  String get reminderTime => 'Time. Android may show it a little later';

  @override
  String get reminderPast => 'Choose a time that hasn\'t passed.';

  @override
  String get onLockScreen => 'On your lock screen';

  @override
  String onLockScreenBody(String text) {
    return '\"$text\" No name or amount is shown.';
  }

  @override
  String get reminderText => 'You have a reminder.';

  @override
  String get reminderChannel => 'Reminders';

  @override
  String notNotified(String name) {
    return '$name isn\'t notified.';
  }

  @override
  String get notificationsBlocked => 'Reminder saved, but Android is blocking notifications.';

  @override
  String get groupsEmpty => 'No groups yet';

  @override
  String get groupsEmptyBody => 'Split a trip, a meal or household bills. You keep the record for everyone.';

  @override
  String get sharedLater => 'Sign in to share a group with people you are linked with.';

  @override
  String get sharedOnHome => 'Add a linked person to a group and it shows in their app too.';

  @override
  String get newGroup => 'New group';

  @override
  String get groupName => 'Group name';

  @override
  String get whoIsIn => 'Who is in it?';

  @override
  String get youKeepIt => 'You keep this record';

  @override
  String get personName => 'Name';

  @override
  String get addName => 'Add this name';

  @override
  String removeName(String name) {
    return 'Remove $name';
  }

  @override
  String get onlyMeLocal => 'Only you keep this';

  @override
  String get onlyMeLocalBody => 'It stays on this phone. The others aren\'t told, and can\'t see or confirm it.';

  @override
  String get localStaysLocal => 'People you are linked with see the group in their app.';

  @override
  String keptByYou(int count) {
    return '$count people, kept by you';
  }

  @override
  String get onlyOnThisPhone => 'Only you';

  @override
  String get everyoneSettled => 'Everyone is settled';

  @override
  String get youAreSettled => 'You are settled';

  @override
  String get groupOwesYou => 'The group owes you';

  @override
  String get youOweGroup => 'You owe the group';

  @override
  String get balances => 'Balances';

  @override
  String get getsBack => 'Gets back';

  @override
  String get owes => 'Owes';

  @override
  String get noExpenses => 'No expenses yet.';

  @override
  String get localNote => 'There are no approvals here. Nobody else can see this group or has confirmed it.';

  @override
  String get addExpense => 'Add expense';

  @override
  String get settleUp => 'Settle up';

  @override
  String get addPerson => 'Add a person';

  @override
  String get addPersonBody => 'They\'re not part of earlier expenses';

  @override
  String get deleteGroupAsk => 'Delete this group?';

  @override
  String get deleteGroupBody =>
      'It stops counting, and moves to \"Deleted entries\" in People. You can bring it back with its history.';

  @override
  String get foreverGroupAsk => 'Delete this group for good?';

  @override
  String get foreverGroupBody =>
      'This removes the group, its expenses, payments and history from this phone. You can\'t undo it.';

  @override
  String paidSplit(String name, int count) {
    return '$name paid, split between $count';
  }

  @override
  String get expense => 'Expense';

  @override
  String get aPayment => 'A payment';

  @override
  String youPaidName(String name) {
    return 'You paid $name';
  }

  @override
  String namePaidYou(String name) {
    return '$name paid you';
  }

  @override
  String namePaidName(String from, String to) {
    return '$from paid $to';
  }

  @override
  String get youPaidThis => 'You paid this';

  @override
  String namePaidThis(String name) {
    return '$name paid this';
  }

  @override
  String get whatFor => 'What was it for?';

  @override
  String get whoPaid => 'Who paid?';

  @override
  String get splitBetween => 'Split equally between';

  @override
  String get notIncluded => 'Not included';

  @override
  String get leftoverNote => 'Leftover paise go to the person who paid, then in the order people joined.';

  @override
  String get correctExpense => 'Edit expense';

  @override
  String get reviewChange => 'Review change';

  @override
  String get correctAsk => 'Save this change?';

  @override
  String get correctBody => 'Payments already recorded stay as they are. These are the balances before and after.';

  @override
  String get saveChange => 'Save change';

  @override
  String get shares => 'Shares';

  @override
  String people2(int count) {
    return 'split between $count';
  }

  @override
  String get removeExpenseAsk => 'Remove this expense?';

  @override
  String get removeExpenseBody =>
      'It stays in the history but no longer counts. Payments stay as they are. These are the balances before and after.';

  @override
  String get settleIntro => 'Ways to settle everyone\'s balance.';

  @override
  String get nothingPaid => 'Nothing here has been paid.';

  @override
  String get nothingToSettle => 'There\'s nothing to pay in this group.';

  @override
  String get settleNote => 'These are suggestions with few payments. Tap one after it has been paid outside the app.';

  @override
  String get recordOther => 'Record another payment';

  @override
  String youPay(String name) {
    return 'You pay $name';
  }

  @override
  String paysYou(String name) {
    return '$name pays you';
  }

  @override
  String paysName(String from, String to) {
    return '$from pays $to';
  }

  @override
  String get recordPayment => 'Record a payment';

  @override
  String get doesntSend => 'This doesn\'t send money';

  @override
  String get doesntSendBody => 'Record a payment that already happened, such as cash or UPI.';

  @override
  String get whoReceived => 'Who received it?';

  @override
  String mostFits(String limit) {
    return 'The most that fits is $limit.';
  }

  @override
  String get countsAtOnce => 'It counts as soon as it\'s saved, because you keep this record.';

  @override
  String get savePayment => 'Save payment';

  @override
  String get removePaymentAsk => 'Remove this payment?';

  @override
  String get removePaymentBody => 'The amount counts as owed again. The history shows that it was removed.';

  @override
  String get activityEmpty => 'Nothing here yet';

  @override
  String get activityEmptyBody => 'Everything you record appears here, newest first.';

  @override
  String get nothingMatches => 'Nothing matches';

  @override
  String get nothingMatchesBody => 'Change or clear the filter.';

  @override
  String eventCorrected(String name) {
    return '$name was edited';
  }

  @override
  String eventDeleted(String name) {
    return '$name was deleted';
  }

  @override
  String eventBroughtBack(String name) {
    return '$name was brought back';
  }

  @override
  String eventRemoved(String name) {
    return '$name was removed';
  }

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get filter => 'Filter';

  @override
  String get filterOn => 'Filter is on';

  @override
  String get showMore => 'Show more';

  @override
  String get kind => 'Kind';

  @override
  String get status => 'Status';

  @override
  String get all => 'All';

  @override
  String get any => 'Any';

  @override
  String get current => 'Current';

  @override
  String get person => 'Person';

  @override
  String get everyone => 'Everyone';

  @override
  String get group => 'Group';

  @override
  String get from => 'From';

  @override
  String get to => 'To';

  @override
  String get show => 'Show';

  @override
  String get backup => 'Backup';

  @override
  String get lastBackup => 'Last backup';

  @override
  String get never => 'Never';

  @override
  String get todayWord => 'Today';

  @override
  String get neverBody => 'If you lose this phone, your records are gone.';

  @override
  String madeOnChanged(String day) {
    return 'Made on $day. You\'ve changed records since then.';
  }

  @override
  String madeOnSame(String day) {
    return 'Made on $day. Nothing has changed since then.';
  }

  @override
  String madeOnRestored(String day) {
    return 'Made on $day. You\'ve restored other records since then.';
  }

  @override
  String get noneSinceRestore => 'None since you restored';

  @override
  String get restoredCopy => 'The backup file you restored is your only copy outside this phone. Keep it.';

  @override
  String get restoredCopyChanged => 'You\'ve changed records since you restored. They aren\'t in a backup file yet.';

  @override
  String get lastRestore => 'Last restore';

  @override
  String lastRestoreBody(String day, String made) {
    return 'Restored on $day, from a backup made on $made';
  }

  @override
  String madeOn(String day) {
    return 'Made on $day';
  }

  @override
  String get backUpNow => 'Back up now';

  @override
  String get backUpFirst => 'Back up first';

  @override
  String get safetyBackups => 'Safety backups';

  @override
  String get remindOld => 'Remind me when it\'s old';

  @override
  String get whatsIncluded => 'What\'s included';

  @override
  String get whatsIncludedBody =>
      'Private entries, local groups, their history, and settings. App lock stays with this phone and isn\'t included.';

  @override
  String get choosePass => 'Choose a passphrase';

  @override
  String get passphrase => 'Passphrase';

  @override
  String get passHelp => 'At least 12 characters. Four or more unrelated words are easier to remember.';

  @override
  String passShort(int count) {
    return 'Use at least $count characters.';
  }

  @override
  String get typeAgain => 'Type it again';

  @override
  String get passDiffer => 'The two don\'t match.';

  @override
  String get showPass => 'Show passphrase';

  @override
  String get showPassBody => 'Check that nobody can see your screen';

  @override
  String get tooShort => 'Too short';

  @override
  String get weak => 'Easy to guess';

  @override
  String get fair => 'Acceptable';

  @override
  String get strong => 'Strong';

  @override
  String characters(int count) {
    return '$count characters';
  }

  @override
  String get cantRecover => 'We can\'t recover it';

  @override
  String get cantRecoverBody =>
      'Without this passphrase, nobody can open the backup, including us. We don\'t save it, not even as a draft.';

  @override
  String get chooseWhere => 'Choose where to save';

  @override
  String get makingBackup => 'Making the backup';

  @override
  String get backupMade => 'Backup made and checked';

  @override
  String get savedWhere => 'Saved where you chose. If you move or delete it, we won\'t know.';

  @override
  String get cantOpenBackup => 'The backup can\'t be opened';

  @override
  String get wrongPassphrase => 'Wrong passphrase, or the file is damaged.';

  @override
  String get newerBackup => 'It was made by a newer version of the app. Install the latest version first.';

  @override
  String get notABackup => 'This isn\'t a complete Samvahi backup file.';

  @override
  String get notEnoughSpace => 'Not enough space';

  @override
  String get didntWork => 'That didn\'t work';

  @override
  String get didntWorkBody => 'Your records haven\'t changed. Try again.';

  @override
  String get nothingChanged => 'Nothing was changed.';

  @override
  String get chooseFile => 'Choose the backup file';

  @override
  String get fileChosen => 'File chosen';

  @override
  String get chooseFileBody => 'It opens your phone\'s file list';

  @override
  String get checkBackup => 'Check the backup';

  @override
  String get checking => 'Checking';

  @override
  String get beforeRestore => 'Before you restore';

  @override
  String get inBackup => 'In the backup';

  @override
  String get onPhoneNow => 'On this phone now';

  @override
  String get phoneLocked => 'A locked file that we can\'t open. It will be kept.';

  @override
  String get newerLeaveBody => 'They\'ll be in the safety backup we make first.';

  @override
  String get neverMixes => 'Restoring replaces your records and never mixes the two.';

  @override
  String get replaceAsk => 'Replace the records on this phone?';

  @override
  String get replaceBody =>
      'We first keep your current records as a safety backup on this phone, and check that it opens.';

  @override
  String get replaceLocked =>
      'The current file stays on this phone as a safety backup, but the app can\'t open it now.';

  @override
  String get restoring => 'Restoring';

  @override
  String stepOf(int step, int all) {
    return 'Step $step of $all';
  }

  @override
  String get stageSafety => 'Checking your current records';

  @override
  String get stageBuilding => 'Building the restored records';

  @override
  String get stageSwitching => 'Switching to the restored records';

  @override
  String get stopRestore => 'Stop';

  @override
  String get stoppingRestore => 'Stopping';

  @override
  String get canStop => 'You can stop until the last step. Your records stay as they are.';

  @override
  String get cantStop =>
      'This step can\'t be stopped, because the app is changing which records it opens. It only takes a moment.';

  @override
  String get restoreStopped => 'Restore stopped';

  @override
  String get restoreStoppedBody => 'Nothing was changed.';

  @override
  String get powerNote =>
      'If the phone turns off, you\'ll have either your old records or the restored ones, complete.';

  @override
  String get restored => 'Records restored';

  @override
  String get safetyKept => 'Safety backup kept';

  @override
  String get safetyKeptBody => 'Your records from before are in Safety backups.';

  @override
  String get noSafety => 'No safety backups';

  @override
  String get noSafetyBody => 'One is made each time you restore a backup.';

  @override
  String keptOn(String day) {
    return 'Replaced on $day';
  }

  @override
  String get lockedFile => 'Locked file without a key';

  @override
  String get safetyNote => 'A safety backup is lost with the phone. Make a normal backup too.';

  @override
  String get safetyUntil => 'It\'s kept until you delete it.';

  @override
  String get goBackToIt => 'Go back to it';

  @override
  String get goBackToItBody => 'Your current records become a safety backup';

  @override
  String get deleteSafetyAsk => 'Delete this safety backup?';

  @override
  String get deleteSafetyBody => 'Its records are removed from this phone. You can\'t undo it.';

  @override
  String get deleteLockedBody =>
      'If its key ever became available again, this file would be needed. You can\'t undo it.';

  @override
  String get onThisPhone => 'On this phone';

  @override
  String get about => 'About';

  @override
  String get privacyTitle => 'Privacy and app lock';

  @override
  String get notifications => 'Notifications and reminders';

  @override
  String get appearance => 'Appearance';

  @override
  String get samePhone => 'Same as phone';

  @override
  String get light => 'Light';

  @override
  String get dark => 'Dark';

  @override
  String get help => 'Help';

  @override
  String get legal => 'Legal';

  @override
  String get hideAmountsBody => 'Replaces every amount with dots. An amount you\'re typing stays visible';

  @override
  String get appLock => 'App lock';

  @override
  String get appLockBody => 'Fingerprint, face or phone PIN';

  @override
  String get lockAfter => 'Lock after leaving the app';

  @override
  String get atOnce => 'At once';

  @override
  String get oneMinute => '1 minute';

  @override
  String get fiveMinutes => '5 minutes';

  @override
  String get recentApps => 'Recent apps';

  @override
  String get recentNew => 'Your records are never shown there';

  @override
  String get recentOld =>
      'Covered while app lock or hidden amounts is on. Otherwise this Android version may show a preview';

  @override
  String get screenshots => 'Screenshots';

  @override
  String get screenshotsNew => 'Blocked on passphrase, backup and locked screens';

  @override
  String get screenshotsOld =>
      'Blocked everywhere while app lock or hidden amounts is on, because of this Android version';

  @override
  String get keyProtection => 'Key protection';

  @override
  String get keyStrongBox => 'Separate security chip';

  @override
  String get keyHardware => 'Secure hardware';

  @override
  String get keySoftware => 'Software only. This phone offers no secure hardware for it';

  @override
  String get keyUnknown => 'This phone doesn\'t say';

  @override
  String get cantDo => 'What these can\'t do';

  @override
  String get cantDoBody =>
      'Hiding amounts isn\'t encryption. Blocking screenshots can\'t stop a photo taken with another phone. App lock can\'t protect a phone controlled by harmful software, or a screen someone else can see.';

  @override
  String get eraseTitle => 'Erase private records';

  @override
  String get eraseSub => 'From this phone';

  @override
  String get eraseAsk => 'Erase all private records?';

  @override
  String eraseBody(String what) {
    return '$what will be removed from this phone, with their history. You can\'t undo it.';
  }

  @override
  String get eraseWord => 'ERASE';

  @override
  String typeErase(String word) {
    return 'Type $word to continue';
  }

  @override
  String get eraseSafety => 'Erase safety backups too';

  @override
  String get erase => 'Erase';

  @override
  String get erased => 'Your records were erased';

  @override
  String get androidBlocks => 'Android is blocking notifications';

  @override
  String get androidBlocksBody => 'The app still works. You won\'t see reminders.';

  @override
  String get allow => 'Allow';

  @override
  String get debtReminders => 'Debt reminders';

  @override
  String get backupReminders => 'Backup reminders';

  @override
  String get noNames => 'Lock-screen messages never include names or amounts.';

  @override
  String get reduceTransparency => 'Reduce transparency';

  @override
  String get reduceTransparencyBody => 'Uses solid surfaces';

  @override
  String get reduceMotion => 'Reduce motion';

  @override
  String get reduceMotionBody => 'Your phone\'s own setting is always followed';

  @override
  String get helpWords => 'What do \"to you\" and \"from you\" mean?';

  @override
  String get helpWordsBody =>
      '\"To you\" is money you expect to get. \"From you\" is money you still have to pay.\nThese amounts are only what you wrote down. Nobody else has confirmed them.\nThe app doesn\'t add them together, because money you expect isn\'t money you have.';

  @override
  String get helpProof => 'Is an entry proof of payment?';

  @override
  String get helpProofBody =>
      'No. The app records what you tell it. It can\'t see your bank, UPI or cash.\nIf an amount is unclear, check it with the other person before anyone pays again.';

  @override
  String get helpLost => 'I lost my phone';

  @override
  String get helpLostBody =>
      'Your records were only on that phone and in backups you made. We don\'t have a copy.\nWith a backup file and its passphrase, you can restore them on another phone.\nWithout a backup, they can\'t be recovered.\nThe records on the lost phone are encrypted. How safe they are also depends on its screen lock.';

  @override
  String get previewOwnOnly => 'Only your own amount is shown, because you’ve left this group.';

  @override
  String get helpGoogle => 'I can’t use my Google account';

  @override
  String get helpGoogleBody =>
      'Google is the only way to sign in. No one can give you access by name, email or a support request, because the app can’t prove who you are.\nIf the problem is temporary, a phone that is still signed in shows its saved shared records. Entries waiting to be sent stay on that phone.\nIf the account is gone for good, you can’t get back into its shared accounts and groups. The other people keep their records. Unsent entries can be seen on a phone that still has them, but never sent from another account.\nPrivate records and local groups don’t depend on Google. They stay on your phone and in your backups.';

  @override
  String get helpNew => 'I have a new phone';

  @override
  String get helpNewBody =>
      'On the old phone, make a backup and save it where the new phone can reach it.\nOn the new phone, install the app, then choose Settings, Backup, Restore a backup.\nCheck your records before you erase the old phone.';

  @override
  String get helpPass => 'I forgot my backup passphrase';

  @override
  String get helpPassBody =>
      'We can\'t open the backup or reset its passphrase. Nobody can.\nIf your records are still on this phone, make a new backup with a new passphrase.';

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get terms => 'Terms';

  @override
  String get licences => 'Open-source licences';

  @override
  String get legalNote =>
      'This app records what you tell it. It isn\'t a bank, wallet or lender, and a record isn\'t proof of payment.';

  @override
  String daysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count days ago', one: 'Yesterday');
    return '$_temp0';
  }

  @override
  String afterDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'After $count days', one: 'After 1 day');
    return '$_temp0';
  }

  @override
  String recordCounts(int entries, int groups) {
    String _temp0 = intl.Intl.pluralLogic(
      entries,
      locale: localeName,
      other: '$entries private entries',
      one: '1 private entry',
    );
    String _temp1 = intl.Intl.pluralLogic(
      groups,
      locale: localeName,
      other: '$groups local groups',
      one: '1 local group',
    );
    return '$_temp0 and $_temp1';
  }

  @override
  String newerLeave(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count newer changes will leave your current records',
      one: '1 newer change will leave your current records',
    );
    return '$_temp0';
  }

  @override
  String freeUp(int count) {
    return 'Free up about $count MB, then try again. Your records haven\'\'t changed.';
  }

  @override
  String eraseSafetyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count safety backups still contain these records',
      one: '1 safety backup still contains these records',
    );
    return '$_temp0';
  }

  @override
  String get account => 'Account';

  @override
  String get developmentOnly => 'Development version only';

  @override
  String get accountSends =>
      'Signing in shares your name, email address and picture with Google and our server. Your own records are then saved on our server too, so they come back on a new phone; whoever runs the server is able to read them. Each account sees only its own records. Signing out shows the guest records again.';

  @override
  String get accountUnavailable => 'This account\'s data on this phone could not be opened. Nothing was deleted.';

  @override
  String get signedIn => 'Signed in';

  @override
  String get profileIntro =>
      'Choose the name that people you share with will see. It is saved on our server when you press Save.';

  @override
  String get displayName => 'Name shown to others';

  @override
  String get adultConfirm => 'I am 18 or older';

  @override
  String get saveProfile => 'Save';

  @override
  String get signOutOthers => 'Sign out other devices';

  @override
  String otherDevicesSignedOut(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count other devices signed out',
      one: '1 other device signed out',
      zero: 'No other devices were signed in',
    );
    return '$_temp0';
  }

  @override
  String get sessionEnded => 'This phone was signed out. Sign in again. Nothing waiting to be sent was deleted.';

  @override
  String get serverFailed => 'The server could not complete this. Check your connection and try again.';

  @override
  String get signInGoogle => 'Sign in with Google';

  @override
  String get signOut => 'Sign out';

  @override
  String get signInFailed => 'Sign-in did not finish. Check your connection and try again.';

  @override
  String get refresh => 'Refresh';

  @override
  String get unnamed => 'Unnamed';

  @override
  String get copy => 'Copy';

  @override
  String get close => 'Close';

  @override
  String get send => 'Send';

  @override
  String get sharedAccounts => 'Shared accounts';

  @override
  String get sharedAccount => 'Shared account';

  @override
  String get noSharedAccounts => 'No shared accounts yet';

  @override
  String get noSharedAccountsBody =>
      'A shared account records money one person holds for another. Both people approve each entry.';

  @override
  String get inviteSomeone => 'Invite someone';

  @override
  String get enterCode => 'Enter a code';

  @override
  String get inviteCode => 'Invitation code';

  @override
  String get inviteCodeBody =>
      'Give this code to one person. It works once, for 24 hours, and is shown only now. You approve them before they see anything.';

  @override
  String get codeNotAccepted => 'That code was not accepted.';

  @override
  String askedToJoin(String name, String code) {
    return 'You asked to join $name. Tell them your check code: $code. Nothing is shared until they approve.';
  }

  @override
  String wantsToJoin(String name) {
    return '$name wants to join a shared account with you.';
  }

  @override
  String checkCodeBody(String code) {
    return 'Ask them for their check code. Approve only if it is $code.';
  }

  @override
  String get codesMatch => 'The codes match, allow';

  @override
  String get doNotAllow => 'Do not allow';

  @override
  String waitingForYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries waiting for you',
      one: '1 entry waiting for you',
    );
    return '$_temp0';
  }

  @override
  String yoursTheyHold(String name) {
    return 'Your money held by $name';
  }

  @override
  String theirsYouHold(String name) {
    return '$name\'s money held by you';
  }

  @override
  String get confirmedOnly => 'Only entries you have both approved are counted.';

  @override
  String get waitingToSend => 'An entry is waiting to be sent. It is not confirmed.';

  @override
  String get addSharedEntry => 'Add an entry';

  @override
  String get whoseMoney => 'Whose money';

  @override
  String get yourMoney => 'Your money';

  @override
  String get theirMoney => 'Their money';

  @override
  String get kindHandedOver => 'Handed over to hold';

  @override
  String get kindReturned => 'Given back';

  @override
  String get kindOpening => 'Held from before';

  @override
  String get otherMustApprove => 'Nothing changes until the other person approves.';

  @override
  String get stateConfirmed => 'Approved by both';

  @override
  String get stateWaitingThem => 'Waiting for their approval';

  @override
  String get stateWaitingYou => 'Waiting for your approval';

  @override
  String get stateDisputed => 'Disputed';

  @override
  String get stateRejected => 'Rejected';

  @override
  String get stateCancelled => 'Withdrawn';

  @override
  String get stateReversed => 'Replaced by an edit';

  @override
  String get isCorrection => 'Edits an approved entry';

  @override
  String get approve => 'Approve';

  @override
  String get reject => 'Reject';

  @override
  String get disputeEntry => 'Dispute';

  @override
  String get proposeChange => 'Suggest a change';

  @override
  String get withdraw => 'Withdraw';

  @override
  String get correctEntry => 'Edit';

  @override
  String get sharedOffline => 'No connection to the server. Saved information is shown, and nothing was changed there.';

  @override
  String get sharedLimit => 'That is more than can be given back, counting what is already waiting.';

  @override
  String get sharedFixFirst => 'This would take a balance below zero. Edit the later returns first.';

  @override
  String get sharedOutdated => 'Someone changed this first. Check the latest entry and try again.';

  @override
  String get sharedTooMany => 'Too many tries. Wait a while and try again.';

  @override
  String get sharedRefused => 'This could not be done. Nothing was changed.';

  @override
  String get enterAmountAsNumber => 'Enter an amount from ₹0.01 to ₹1,00,00,000, such as 250 or 250.50.';

  @override
  String get notConnected => 'Not connected';

  @override
  String get notSent => 'Not sent';

  @override
  String get noLongerAvailable => 'No longer available';

  @override
  String get accountClosed => 'This account is closed. Its history stays, and nothing can be added or changed.';

  @override
  String get accountGone => 'This account is not available to you.';

  @override
  String get block => 'Block';

  @override
  String get unblock => 'Unblock';

  @override
  String youBlocked(String name) {
    return 'You blocked $name';
  }

  @override
  String get youBlockedBody => 'They can\'t send you new entries or invitations. They are not told.';

  @override
  String get disconnect => 'Disconnect';

  @override
  String disconnectFrom(String name) {
    return 'Disconnect from $name?';
  }

  @override
  String get disconnectBody =>
      'The account closes for both of you and you will no longer see it. Entries waiting for approval are cancelled. This can\'t be undone. These approved amounts stay outstanding:';

  @override
  String disconnectUnsent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries have not been sent and will not be added.',
      one: '1 entry has not been sent and will not be added.',
    );
    return '$_temp0';
  }

  @override
  String get removeUnsent => 'Remove this entry';

  @override
  String unsentBill(String amount) {
    return 'Bill not sent yet: $amount';
  }

  @override
  String get refusedNotice => 'Something you added wasn\'t accepted. Open Samvahi to see why.';

  @override
  String get sharedActivity => 'Shared activity';

  @override
  String get notifyChanges => 'New and changed entries, bills and members';

  @override
  String get notifyDisputes => 'Disputes';

  @override
  String get notifyPayments => 'Payments';

  @override
  String get checkingSent => 'Checking with the server. Don’t enter it again; it is applied only once.';

  @override
  String get noAnswer =>
      'No answer from the server, so it may or may not have gone through. Try again: it won’t be done twice.';

  @override
  String unsentPayment(String amount) {
    return 'Payment not sent yet: $amount';
  }

  @override
  String get invitationOpen => 'An invitation is waiting for someone to use its code.';

  @override
  String get cancelInvitation => 'Cancel the invitation';

  @override
  String get heldByOthers => 'Your money held by others';

  @override
  String get heldForOthers => 'Others\' money you hold';

  @override
  String get labelShared => 'Shared';

  @override
  String get signInToShare => 'To record money you and another person both approve';

  @override
  String get loadingShared => 'Loading…';

  @override
  String get sharedSaved => 'Not connected. Showing what was saved.';

  @override
  String get inviteOrEnter => 'Invite someone, or enter their code';

  @override
  String get openShared => 'People you share with';

  @override
  String sharedWith(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'With $count people', one: 'With 1 person');
    return '$_temp0';
  }

  @override
  String get search => 'Search';

  @override
  String get reports => 'Reports';

  @override
  String get reportDebts => 'Private debts';

  @override
  String get reportGroups => 'Local groups';

  @override
  String get exportCsv => 'Export as a spreadsheet file';

  @override
  String get exportWarning =>
      'The file is not encrypted. Anyone who gets it can read the names, amounts and notes, even while amounts are hidden here.';

  @override
  String get exportAnyway => 'Export';

  @override
  String get exported => 'File saved';

  @override
  String get exportFailed => 'The file couldn’t be saved. Nothing in your records changed.';

  @override
  String get nothingToReport => 'Nothing to report yet.';

  @override
  String get csvDate => 'Date';

  @override
  String get csvWith => 'With';

  @override
  String get csvWhose => 'Whose money';

  @override
  String get csvAmount => 'Amount (INR)';

  @override
  String get csvNote => 'Note';

  @override
  String get csvRepayment => 'Repayment';

  @override
  String get csvPaidBy => 'Paid by';

  @override
  String get csvPaidTo => 'Paid to';

  @override
  String matchingEntries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count matching entries',
      one: '1 matching entry',
      zero: 'Name matches',
    );
    return '$_temp0';
  }

  @override
  String get deleteAccount => 'Delete account';

  @override
  String get deleteAccountBody =>
      'Your sign-in, name, notes and online backup are removed, and your shared accounts close. Entries you both approved stay for the other person, without your name; they may still know it was you. Your own records stay on this phone, as guest records. This can’t be undone.';

  @override
  String get deleteAccountYes => 'Delete my account';

  @override
  String get accountDeleted => 'Your account was deleted.';

  @override
  String get signInAgainToDelete => 'For safety, sign out, sign in again, and delete within 10 minutes.';

  @override
  String get sendUnsentFirst =>
      'Some shared entries haven’t been sent. Send or remove them in Shared accounts first. Nothing was deleted.';

  @override
  String get sharedGroups => 'Shared groups';

  @override
  String get noSharedGroups => 'No shared groups yet';

  @override
  String get noSharedGroupsBody => 'Start one, or join with a code someone sends you.';

  @override
  String get newSharedGroup => 'New shared group';

  @override
  String get joinGroup => 'Join with a code';

  @override
  String get createGroup => 'Create group';

  @override
  String askedToJoinGroup(String group, String name, String code) {
    return 'You asked to join $group, invited by $name. Tell them your check code: $code. You see nothing until they approve.';
  }

  @override
  String wantsToJoinGroup(String name) {
    return '$name wants to join this group.';
  }

  @override
  String wantsToBeGuest(String name, String guest) {
    return '$name says they are $guest. Approving gives them that guest’s history.';
  }

  @override
  String get youAreOwed => 'The group owes you';

  @override
  String get youOwe => 'You owe the group';

  @override
  String get nothingBetween => 'Nothing confirmed is owed';

  @override
  String get underDispute => 'Under dispute';

  @override
  String get groupBalances => 'Who owes what';

  @override
  String get isOwed => 'is owed';

  @override
  String get owesGroup => 'owes';

  @override
  String get settledUp => 'nothing owed';

  @override
  String get waysToSettle => 'Ways to settle';

  @override
  String canPay(String from, String to) {
    return '$from can pay $to';
  }

  @override
  String get suggestionNotPaid => 'These are suggestions. Nothing has been paid.';

  @override
  String get groupBills => 'Bills';

  @override
  String get groupPayments => 'Payments';

  @override
  String get addGroupBill => 'Add a bill';

  @override
  String paidByName(String name) {
    return 'Paid by $name';
  }

  @override
  String get sharedBy => 'Shared by';

  @override
  String get billCancelled => 'Removed';

  @override
  String get disputeBill => 'Dispute';

  @override
  String get withdrawDispute => 'Withdraw dispute';

  @override
  String disputedByNames(String names) {
    return 'Disputed by $names';
  }

  @override
  String get editBill => 'Edit';

  @override
  String get removeBill => 'Remove bill';

  @override
  String get removeBillBody =>
      'Balances are worked out again. Payments already made stay, so someone may now be owed money.';

  @override
  String paidTo(String from, String to) {
    return '$from paid $to';
  }

  @override
  String get payPending => 'Waiting for the receiver';

  @override
  String get payConfirmed => 'Confirmed by the receiver';

  @override
  String get payOnBehalf => 'Recorded for someone who can’t confirm';

  @override
  String get payAcknowledged => 'Acknowledged by an admin';

  @override
  String get payDisputed => 'Disputed by the receiver';

  @override
  String get payCannotConfirm => 'Can’t be confirmed: balances changed';

  @override
  String get payReplaced => 'Replaced by another record';

  @override
  String get payClosed => 'Closed';

  @override
  String get payRejected => 'Rejected';

  @override
  String get payCancelled => 'Withdrawn';

  @override
  String get payReversed => 'Reversed';

  @override
  String reversalAsked(String name) {
    return '$name asked to reverse this';
  }

  @override
  String get stepConfirm => 'I received it';

  @override
  String get stepReject => 'I didn’t receive it';

  @override
  String get stepCancel => 'Withdraw';

  @override
  String get stepAcknowledge => 'Acknowledge for them';

  @override
  String get stepWithdrawAck => 'Withdraw acknowledgement';

  @override
  String get stepDispute => 'Dispute';

  @override
  String get stepReverse => 'Ask to reverse';

  @override
  String get stepAgreeReverse => 'Agree to reverse';

  @override
  String get stepNotPaid => 'No money changed hands';

  @override
  String get stepElsewhere => 'Settled outside this group';

  @override
  String get stepRecordRest => 'Record the part still owed';

  @override
  String get cannotConfirmBody =>
      'If money already changed hands, don’t pay again. Record the part still owed, or say how it was settled.';

  @override
  String get members => 'Members';

  @override
  String get roleOwner => 'Owner';

  @override
  String get roleAdmin => 'Admin';

  @override
  String get roleMember => 'Member';

  @override
  String get guestTag => 'Guest';

  @override
  String get leftTag => 'Left';

  @override
  String get disconnectedTag => 'Cut contact';

  @override
  String get deletedTag => 'Deleted account';

  @override
  String get addGuest => 'Add a person';

  @override
  String get guestName => 'Their name';

  @override
  String get inviteToGroup => 'Invite someone';

  @override
  String get linkGuest => 'Invite them to take over this name';

  @override
  String get makeAdmin => 'Make admin';

  @override
  String get makeMember => 'Make member';

  @override
  String get makeOwner => 'Make owner';

  @override
  String get removeMember => 'Remove from group';

  @override
  String get removeMemberBody => 'They can add nothing more. What they owe or are owed stays.';

  @override
  String get leaveGroup => 'Leave group';

  @override
  String get leaveGroupBody => 'You can add nothing more. What you owe or are owed stays, and you can still settle it.';

  @override
  String get closeGroup => 'Close group';

  @override
  String get closeGroupBody => 'No new bills or people. It finishes when everything is settled. This can’t be undone.';

  @override
  String get cutContact => 'Cut contact with this group';

  @override
  String get cutContactBody =>
      'You stop seeing the group and can’t return. Amounts you owe or are owed stay in the others’ records. This can’t be undone.';

  @override
  String get stateClosing => 'Closing: settle what is left';

  @override
  String get stateFinalized => 'Closed and settled';

  @override
  String get stateFrozen => 'Frozen: nobody can act. Amounts are not settled.';

  @override
  String get youLeft => 'You left this group. You see only what concerns you.';

  @override
  String get copySummary => 'Copy settlement summary';

  @override
  String get summaryCopied => 'Summary copied.';

  @override
  String get showAmountsToCopy => 'Show amounts to copy the summary.';

  @override
  String summaryTitle(String group) {
    return '$group: ways to settle (suggestions, nothing paid yet)';
  }

  @override
  String summaryLine(String from, String to, String amount) {
    return '$from pays $to $amount';
  }

  @override
  String summaryNone(String group) {
    return '$group: nothing confirmed is owed.';
  }

  @override
  String get groupTransferFirst => 'Make someone else the owner before you leave.';

  @override
  String get groupFormerProtected => 'This would add to what someone who left owes, so it isn’t allowed.';

  @override
  String get groupForbidden => 'You aren’t allowed to do that in this group.';

  @override
  String get groupClosedForThis => 'The group is closed to that.';

  @override
  String get groupTooMuch => 'That is more than can be recorded now. Waiting and disputed amounts count.';

  @override
  String get chooseSomeone => 'Choose who shares it.';

  @override
  String get previewTitle => 'Check the change';

  @override
  String get previewBody => 'This is what changes for each person.';

  @override
  String get previewBefore => 'Before';

  @override
  String get previewAfter => 'After';

  @override
  String get previewNoChange => 'Nobody’s balance changes.';

  @override
  String get previewUnavailable =>
      'Balances are worked out again for everyone on the bill. You left the group, so they can’t be shown here.';

  @override
  String get previewWaiting => 'A waiting payment that no longer fits can’t be confirmed afterwards.';

  @override
  String get previewPaymentsStay => 'Payments already made stay as they are. Nobody is told automatically yet.';

  @override
  String get sendCorrection => 'Send change';

  @override
  String get carryOn => 'Continue';

  @override
  String get closeNothingOpen => 'Nothing is open.';

  @override
  String get closeOpenBalances => 'Not settled';

  @override
  String get closeOpenPayments => 'Open payments';

  @override
  String get closeForGood => 'Close for good?';

  @override
  String get closeForGoodBody => 'A closed group can’t be opened again.';

  @override
  String get groupHistory => 'History';

  @override
  String get historyNeedsConnection => 'History needs a connection. Try again when you’re online.';

  @override
  String get csvYourShare => 'Your share';

  @override
  String get hCreate => 'Group created';

  @override
  String get hAddGuest => 'Person added without an account';

  @override
  String get hInvite => 'Invitation made';

  @override
  String get hRedeem => 'Someone asked to join';

  @override
  String get hRefuseJoin => 'Request to join refused';

  @override
  String get hRevokeInvite => 'Invitation cancelled';

  @override
  String get hJoin => 'Person joined';

  @override
  String get hBill => 'Bill added';

  @override
  String get hCorrect => 'Bill edited';

  @override
  String get hVoid => 'Bill removed';

  @override
  String get hDispute => 'Disputed';

  @override
  String get hWithdrawDispute => 'Dispute withdrawn';

  @override
  String get hPay => 'Payment recorded';

  @override
  String get hConfirm => 'Payment confirmed';

  @override
  String get hReject => 'Payment rejected';

  @override
  String get hCancel => 'Payment cancelled';

  @override
  String get hAcknowledge => 'Payment noted by an admin';

  @override
  String get hWithdrawAck => 'Admin’s note withdrawn';

  @override
  String get hReverse => 'Reversal of a payment asked or agreed';

  @override
  String get hNotPaid => 'Marked as not paid';

  @override
  String get hElsewhere => 'Marked as settled another way';

  @override
  String get hLeave => 'Person left';

  @override
  String get hDisconnect => 'Person cut contact';

  @override
  String get hRemove => 'Person removed';

  @override
  String get hMakeAdmin => 'Made an admin';

  @override
  String get hMakeMember => 'Made an ordinary member';

  @override
  String get hMakeOwner => 'Ownership passed';

  @override
  String get hClose => 'Group closing';

  @override
  String get hDeleted => 'Account deleted';

  @override
  String get hOther => 'Change';

  @override
  String closeOpenDisputes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bills are disputed',
      one: '1 bill is disputed',
    );
    return '$_temp0';
  }

  @override
  String byName(String name) {
    return 'By $name';
  }

  @override
  String get groupReportNote =>
      'Group bills count once added. Payments count once confirmed or noted by an admin. Disputed amounts are shown separately.';

  @override
  String get localAndShared => 'Groups on this phone and groups shared with others';

  @override
  String get renameGroup => 'Rename group';

  @override
  String get blockMemberBody =>
      'Their invitations are no longer accepted and their notes on bills stay hidden until you open them. You can still share bills and payments. They are not told.';

  @override
  String get blockedTag => 'Blocked';

  @override
  String get showNote => 'Show note';

  @override
  String get fromCorrection => 'From an edit';

  @override
  String get hRename => 'Renamed the group';

  @override
  String bothWays(String toYou, String fromYou) {
    return 'Owes you $toYou · you owe $fromYou';
  }

  @override
  String entryCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries',
      one: '1 entry',
      zero: 'No entries yet',
    );
    return '$_temp0';
  }

  @override
  String overallOwesYou(String name) {
    return 'Overall, $name owes you';
  }

  @override
  String overallYouOwe(String name) {
    return 'Overall, you owe $name';
  }

  @override
  String get nothingEitherWay => 'Nothing to pay either way';

  @override
  String get addForPerson => 'Add entry';

  @override
  String get removePerson => 'Remove person';

  @override
  String get sharedLoans => 'Shared loans';

  @override
  String owesYouName(String name) {
    return '$name owes you';
  }

  @override
  String youOweName(String name) {
    return 'You owe $name';
  }

  @override
  String get loanByYou => 'You lent';

  @override
  String get loanByThem => 'They lent';

  @override
  String get kindLent => 'Lent';

  @override
  String get kindPaidBack => 'Paid back';

  @override
  String recordedAt(String when) {
    return 'Recorded $when';
  }

  @override
  String get timeLabel => 'Time';

  @override
  String get timeNotSet => 'Not recorded';

  @override
  String linkPerson(String name) {
    return 'Link $name in the app';
  }

  @override
  String get linkBody =>
      'New money you lend or borrow with them is then sent to them to approve. What you recorded before stays private to you.';

  @override
  String get linkGiveCode => 'Give them a code';

  @override
  String get linkEnterCode => 'Enter their code';

  @override
  String linkThisIs(String name) {
    return 'This is $name';
  }

  @override
  String get linkWaiting => 'Waiting for them to enter your code';

  @override
  String get linkNewCode => 'Make a new code';

  @override
  String get linkedHeading => 'Shared with them';

  @override
  String get linkedOpen => 'Open shared entries';

  @override
  String get unlinkPerson => 'Unlink';

  @override
  String get linkedInApp => 'Linked in the app';

  @override
  String willAsk(String name) {
    return '$name will be asked to approve this';
  }

  @override
  String get willAskBody => 'It counts once they approve. It has no due date or reminder.';

  @override
  String get linkCodeBody =>
      'Give this code to one person. It works once, for 24 hours. They are linked as soon as they enter it and confirm your name.';

  @override
  String get sixDigitCode => '6-digit code';

  @override
  String get checkCode => 'Check';

  @override
  String linkWith(String name) {
    return 'Link with $name?';
  }

  @override
  String get linkConfirmBody =>
      'Only say yes if you know them. New money either of you records with the other is sent for approval.';

  @override
  String get yesLink => 'Yes, link';

  @override
  String get noSharedYet => 'Nothing shared yet. New entries you add here are sent to them to approve.';

  @override
  String get recordPaidBack => 'Record money paid back';

  @override
  String unlinkAsk(String name) {
    return 'Unlink $name?';
  }

  @override
  String get unlinkBody =>
      'Shared entries are no longer shown under this name. The shared account itself stays for both of you.';

  @override
  String get blockOrDisconnect => 'Block or disconnect';

  @override
  String get newMember => 'New member';

  @override
  String get newMemberName => 'New member\'s name';

  @override
  String get yourName => 'Your name';

  @override
  String get yourNameBody => 'Shown to people you share with. Your email comes from Google and is changed there.';

  @override
  String get nameSaved => 'Name saved';

  @override
  String get setOffDone => 'Set off';

  @override
  String get allSetOff => 'Cancelled out by money the other way';

  @override
  String get setOffLabel => 'Set off';

  @override
  String get setOffNote => 'Money going both ways is set off, so only the difference is owed.';

  @override
  String paysYouBack(String name) {
    return '$name paid you back';
  }

  @override
  String youPayBack(String name) {
    return 'You paid $name back';
  }

  @override
  String stillOwed(String amount) {
    return 'Still owed: $amount';
  }

  @override
  String get newGroupChoice => 'New group';

  @override
  String get totalEven => 'Overall, nothing either way';

  @override
  String get totalToYou => 'Overall, coming to you';

  @override
  String get totalFromYou => 'Overall, going from you';

  @override
  String get renamePerson => 'Rename';

  @override
  String get linkedTag => 'Linked';

  @override
  String linkedNames(String names) {
    return 'Linked with you: $names';
  }

  @override
  String get shareGroupBody => 'Share this group so it shows in their app.';

  @override
  String get shareGroup => 'Share group';

  @override
  String get shareGroupAsk => 'Share this group?';

  @override
  String shareGroupAskBody(String names) {
    return '$names will see its bills and payments, and they are saved online. Payments someone else received wait until that person confirms them. A copy of this group stays under deleted items on this phone.';
  }

  @override
  String willShare(String names) {
    return '$names will see this group in their app.';
  }

  @override
  String get shareFailed => 'Not everything was shared. Open the group and try again.';

  @override
  String get cantMove =>
      'A payment here is more than what is owed now, after an edit. Remove that payment, then share the group.';

  @override
  String get groupUnsettled => 'Settle what you owe or are owed here first.';

  @override
  String get deleteShared => 'Delete group';

  @override
  String get deleteSharedAsk => 'Delete this group?';

  @override
  String get deleteSharedBody =>
      'It is removed from your list. Others who joined keep it, and it comes back if something new happens in it.';

  @override
  String shareWithName(String name) {
    return 'Share with $name';
  }

  @override
  String get yourPeople => 'Your people';

  @override
  String get addWithCode => 'Or add with a code';

  @override
  String get cloudTitle => 'Online backup';

  @override
  String get cloudBody => 'Your records are saved online when there is internet.';

  @override
  String get cloudDone => 'Your records are saved online.';

  @override
  String get cloudOffline => 'Waiting for internet. Everything is kept on this phone and saved online later.';

  @override
  String get cloudNewer => 'The online copy was made by a newer version. Update the app to bring it here.';

  @override
  String get cloudLarge => 'There are too many records to save online. They are still on this phone.';

  @override
  String get cloudFailed => 'Couldn\'t save online just now. It will be tried again.';

  @override
  String get moveTitle => 'Records already on this phone';

  @override
  String get moveBody =>
      'Move them into this account? They will be saved online and shown only when this account is signed in. If you keep them for guest use, you\'ll see them after signing out.';

  @override
  String get moveRecords => 'Move into this account';

  @override
  String get keepRecords => 'Keep as guest records';

  @override
  String get shareReport => 'Share or save';

  @override
  String get sharePdf => 'Share as PDF';

  @override
  String get shareExcel => 'Share as Excel';

  @override
  String get savePdf => 'Save PDF to this phone';

  @override
  String get saveExcel => 'Save Excel to this phone';

  @override
  String updateTitle(String version) {
    return 'Update available: $version';
  }

  @override
  String get updateBody => 'Your records stay as they are. Android may ask you to confirm the install.';

  @override
  String get updateNow => 'Download and update';

  @override
  String get updateDownloading => 'Downloading. You can use other apps; come back here to install.';

  @override
  String get updatePermission =>
      'Allow Samvahi to install updates on the screen that opened, then come back. The install carries on by itself.';

  @override
  String get updateInstall => 'Install';

  @override
  String get updateOffline => 'Couldn\'t download. Check the internet and try again.';

  @override
  String get updateFailed => 'The update couldn\'t be installed. Your app and records are unchanged.';

  @override
  String get checkUpdates => 'Check for updates';

  @override
  String get updateChecking => 'Checking';

  @override
  String get updateNone => 'You have the latest version';

  @override
  String get updatesReleaseOnly => 'The released app updates itself. This one is installed from a computer.';

  @override
  String get settleWho => 'Settle up: who pays';

  @override
  String get settleTo => 'Pays to';

  @override
  String get settleNothing => 'Settle up: nothing left to pay';

  @override
  String get youSent => 'You sent';

  @override
  String get youReceived => 'You received';

  @override
  String sentTo(String name) {
    return 'You sent $name';
  }

  @override
  String receivedFrom(String name) {
    return 'You received from $name';
  }

  @override
  String get addNumber => 'Add another number';

  @override
  String get takeAway => 'Take a number away';

  @override
  String get waitingHeading => 'Waiting for you';

  @override
  String get openIt => 'Open';

  @override
  String remindName(String name) {
    return 'Remind $name';
  }

  @override
  String get reminderSent => 'Reminder sent';

  @override
  String get reminderSoon => 'A reminder was sent a little while ago. Try again later.';

  @override
  String get reminderNothing => 'Nothing is waiting for them.';

  @override
  String get qrCode => 'QR code';

  @override
  String get scanQr => 'Scan QR code';

  @override
  String get notThatQr => 'That isn\'t the right Samvahi QR code.';

  @override
  String get scanFailed => 'Couldn\'t open the scanner. Type the code instead.';

  @override
  String get groupCodeBody =>
      'Show this to everyone who is joining. It works for 24 hours, and you approve each person before they see anything.';

  @override
  String get cloudConflict =>
      'This phone\'s records and the online copy don\'t fit together, so neither was changed. Make a backup file, then check the latest entries on both phones.';

  @override
  String cloudSavedAt(String when) {
    return 'Last saved online: $when.';
  }

  @override
  String get cloudNearFull => 'The online copy is nearly full. Keep backup files too.';

  @override
  String get opensInBrowser => 'Opens in your browser';

  @override
  String get deleteAccountPage => 'How to delete your account';

  @override
  String pageNotOpened(String address) {
    return 'Couldn\'t open the page. It is at $address';
  }

  @override
  String get termsBody =>
      'Samvahi keeps a record of money between people. It never moves, holds or lends money. A record here is not a contract or proof of payment.\n\nYou must be 18 or older. Record only what is true, about people you really deal with.\n\nWhat you record in a shared account or group is seen by the people in it.\n\nSamvahi is free and provided as it is. It may have faults or be unavailable, so keep your own backups of anything important.\n\nYou can stop using it at any time, and you can delete your account.\n\nContact: samvahi48@gmail.com';

  @override
  String takenOffTheirs(String name) {
    return 'Taken off what $name owes you.';
  }

  @override
  String takenOffYours(String name) {
    return 'Taken off what you owe $name.';
  }
}
