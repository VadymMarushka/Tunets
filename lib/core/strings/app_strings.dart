/// All user-facing strings. The interface language is English (LR2);
/// keeping strings here makes adding other languages later straightforward.
abstract final class AppStrings {
  static const appName = 'Tunets';
  static const tagline = 'Every catch, remembered.';

  // Navigation
  static const navHome = 'Home';
  static const navTrips = 'Trips';
  static const navProfile = 'Profile';
  static const back = 'Back';
  static const expandNavigation = 'Expand navigation';
  static const collapseNavigation = 'Collapse navigation';
  static const showPassword = 'Show password';
  static const hidePassword = 'Hide password';

  // Auth: sign in (S-1)
  static const signIn = 'Sign in';
  static const email = 'Email';
  static const password = 'Password';
  static const forgotPassword = 'Forgot password?';
  static const newHere = 'New here?';
  static const register = 'Register';

  // Auth: register (S-2)
  static const createAccount = 'Create account';
  static const createAccountSubtitle = 'Start your fishing diary.';
  static const name = 'Name';
  static const confirmPassword = 'Confirm password';
  static const passwordHint = 'At least 8 characters';
  static const alreadyHaveAccount = 'Already have an account?';

  // Auth: reset password (S-3)
  static const resetPassword = 'Reset password';
  static const resetPasswordDescription =
      'Enter the email you used to register. '
      'We will send you a link to create a new password.';
  static const sendResetLink = 'Send reset link';
  static const checkInbox = 'Check your inbox.';

  /// Followed by the email in bold (mockup).
  static const resetLinkSentTo = 'We sent a reset link to ';
  static const rememberedIt = 'Remembered it?';
  static const backToSignIn = 'Back to sign in';

  // Home (S-4)
  static const goodMorning = 'Good morning';
  static const goodAfternoon = 'Good afternoon';
  static const goodEvening = 'Good evening';
  static String greeting(String salutation, String name) =>
      '$salutation, $name';
  static const synced = 'Synced';
  static const offline = 'Offline';
  static const recentTrips = 'Recent trips';
  static const seeAll = 'See all';
  static const seeAllTrips = 'See all trips';
  static const addTrip = 'Add trip';
  static const summary = 'Summary';
  static const tripsThisMonth = 'Trips this month';
  static const totalCatch = 'Total catch';
  static const homeEmptyMessage =
      'Log your first fishing trip: weather, tackle and every catch in one '
      'place.';
  static const bestCatch = 'Best catch';

  // Trips list (S-5)
  static const searchByWaterBody = 'Search by water body';
  static const filterAll = 'All';
  static const filterThisMonth = 'This month';
  static const filterThisYear = 'This year';
  static String tripsCount(int count) => count == 1 ? '1 trip' : '$count trips';
  static const noTripsYet = 'No trips yet';
  static const noTripsYetMessage = 'Trips you log will appear here.';
  static const addFirstTrip = 'Add your first trip';
  static const noMatchingTrips = 'No matching trips';
  static const noMatchingTripsMessage =
      'Try another water body or change the filter.';
  static const selectTripHint = 'Select a trip to see its details.';

  // Trip details (S-7)
  static const tripDetails = 'Trip details';
  static const open = 'Open';
  static const edit = 'Edit';
  static const delete = 'Delete';
  static const weather = 'Weather';
  static const temperature = 'Temperature';
  static const pressure = 'Pressure';
  static const wind = 'Wind';
  static const tackle = 'Tackle';
  static const catchTitle = 'Catch';
  static String catchWithCount(int fish) =>
      fish == 1 ? 'Catch · 1 fish' : 'Catch · $fish fish';
  static String fishCount(int fish) => fish == 1 ? '1 fish' : '$fish fish';
  static const total = 'Total';
  static const noCatch = 'No catch';
  static const noCatchMessage = 'No catch on this trip.';
  static const notes = 'Notes';
  static const deleteTripTitle = 'Delete this trip?';
  static const deleteTripMessage = 'This action cannot be undone.';
  static const tripDeleted = 'Trip deleted';

  // Trip form (S-6)
  static const editTrip = 'Edit trip';
  static const trip = 'Trip';
  static const date = 'Date';
  static const time = 'Time';
  static const waterBody = 'Water body';
  static const waterBodyRequired = 'Water body *';
  static const waterBodyHint = 'e.g. Lake Svitiaz';

  // Hints inside empty fields (placeholders)
  static const nameHint = 'e.g. Vadym';
  static const emailHint = 'e.g. name@example.com';
  static const passwordEnterHint = 'Your password';
  static const passwordNewHint = 'At least 8 characters';
  static const passwordRepeatHint = 'Type the password again';
  static const currentPasswordHint = 'Your current password';
  static const temperatureHint = 'e.g. 14';
  static const pressureHint = 'e.g. 1016';
  static const windSpeedHint = 'e.g. 3';
  static const tackleHint = 'e.g. Spinning rod 2.4 m';
  static const weightHint = 'e.g. 1.5';
  static const countHint = 'e.g. 1';
  static const waterBodyIsRequired = 'Water body is required';
  static const waterBodyTooLong = 'Water body must be at most 60 characters';
  static const temperatureC = 'Temperature, °C';
  static const pressureHpa = 'Pressure, hPa';
  static const windSpeed = 'Wind speed, m/s';
  static const windDirection = 'Wind direction';
  // Shorter Android labels (two fields side by side on a phone).
  static const windSpeedShort = 'Wind, m/s';
  static const direction = 'Direction';
  static const select = 'Select';
  static const addTackle = 'Add tackle';
  static const tackleName = 'Tackle name';
  static const add = 'Add';
  static const addCatch = 'Add catch';
  static String catchNumber(int n) => 'Catch $n';
  static const species = 'Species';
  static const selectSpecies = 'Select species';
  static const weightKg = 'Weight, kg';
  static const count = 'Count';
  static const notesHint = 'Bait, spot, bites, anything worth remembering';
  static const save = 'Save';
  static const cancel = 'Cancel';
  static const remove = 'Remove';
  static const tripSaved = 'Trip saved';
  static const tripUpdated = 'Changes saved';
  static const savingTrip = 'Saving…';

  // Trip location (device GPS) and weather from Open-Meteo (LR6, task 9)
  static const location = 'Location';
  static String locationSaved(String coordinates) =>
      'Location saved ($coordinates)';
  static const gettingLocation = 'Getting location…';
  static const noLocation = 'No location';
  static const useCurrentLocation = 'Use current location';
  static const update = 'Update';
  static const openOnMap = 'Open on map';
  static const couldNotOpenMap = "Couldn't open the map";
  static const fillWeather = 'Fill weather';
  static const fillWeatherHint =
      'Weather at the trip location and time, from Open-Meteo. '
      'You can change the values before saving.';
  static const fillWeatherOffline =
      'Available online. Enter the weather by hand, or fill it in later '
      'at home: past days are in the weather archive too.';
  static const fillWeatherNoLocation =
      'Save the trip location to fill the weather';
  static const weatherFilled = 'Weather filled in — you can edit it';

  // Location problems (trip form and the Home conditions card)
  static const locationOff = 'Location is turned off on this device.';
  static const locationOffWindows =
      'Location is off. Turn it on in Settings → Privacy & security → '
      'Location, and let desktop apps access your location.';
  static const locationDenied = 'Location access was not allowed.';
  static const locationBlocked =
      'Location is blocked for Tunets. Allow it in the app settings.';
  static const locationUnavailable =
      "Couldn't get the location. Try again in the open.";
  static const allowLocation = 'Allow location';
  static const openSettings = 'Open settings';
  static const tryAgain = 'Try again';

  // Home: fishing conditions card (Open-Meteo forecast for the location)
  static const fishingConditions = 'Fishing conditions';
  static const conditionsAllowLocation =
      'Allow location to see the conditions where you fish.';
  static const conditionsNeedNetwork =
      'Connect to the internet to load the forecast.';
  static const conditionsLoading = 'Loading the forecast…';
  static const refresh = 'Refresh';
  static const biteGood = 'Good bite';
  static const biteFair = 'Fair bite';
  static const bitePoor = 'Poor bite';
  static const biteStable = 'Steady pressure, light wind';
  static const bitePressureFalling = 'Pressure falling fast';
  static const biteStrongWind = 'Strong wind';
  static const biteChanging = 'Pressure or wind changing';
  static const sunrise = 'Sunrise';
  static const sunset = 'Sunset';
  static const today = 'Today';
  static const tomorrow = 'Tomorrow';
  static const pressureRising = 'Pressure rising';
  static const pressureFalling = 'Pressure falling';
  static const pressureSteady = 'Pressure steady';
  static String pressureLast3h(String change) => '$change hPa in 3 h';
  static String pressureNext6h(String change) => '$change hPa next 6 h';
  static String updatedAt(String when) => 'Updated $when';
  static String offlineUpdatedAt(String when) => 'Offline · updated $when';
  static String notUpdatedAt(String when) => 'Not updated · from $when';
  static const sky = {
    'clear': 'Clear',
    'partlyCloudy': 'Partly cloudy',
    'cloudy': 'Cloudy',
    'fog': 'Fog',
    'drizzle': 'Drizzle',
    'rain': 'Rain',
    'snow': 'Snow',
    'storm': 'Thunderstorm',
  };

  // Species list (Firestore, copy on the device)
  static const speciesOffline =
      'Connect to the internet to load the species list';
  static const speciesLoading = 'Loading species…';

  // Cloud sync (offline indicator)
  static const offlineHint =
      'Showing saved data. Changes will sync when you are back online.';
  static const syncing = 'Not synced yet';
  static const syncingHint =
      'Some changes are waiting to be sent to the cloud.';

  // Sharing (Android)
  static const share = 'Share';
  static String shareText({
    required String waterBody,
    required String date,
    required String catchSummary,
  }) => 'Fishing trip: $waterBody, $date. $catchSummary (Tunets)';

  // Keyboard shortcuts (Windows)
  static const shortcutNewTrip = 'Ctrl+N';
  static const shortcutSave = 'Ctrl+S';
  static const shortcutDelete = 'Del';
  static const fixFormErrors = 'Fix the fields marked below.';
  static const cantSaveYet = "Can't save yet";
  static const numberRequired = 'Enter a number';
  static const wholeNumberRequired = 'Enter a whole number';
  static const mustBePositive = 'Must be greater than 0';
  static const speciesRequired = 'Select the species';
  static const tripsLoadFailed = "Couldn't load your trips";
  static const retry = 'Retry';

  // Photos (FR-5): picked, checked, shrunk and uploaded to the cloud storage
  static const addPhoto = 'Add photo';
  static const tripPhoto = 'Trip photo';
  static const addTripPhoto = 'Add trip photo';
  static const changePhoto = 'Change photo';
  static const takePhoto = 'Take photo with camera';
  static const chooseFromGallery = 'Choose from gallery';
  static const removePhoto = 'Remove photo';
  static const dragPhotoHere = 'Drag a photo here';
  static const browseFilesPrefix = 'or ';
  static const browseFiles = 'browse files';
  static const photoRequirements = 'JPG or PNG, up to 5 MB';
  static const dropImageOrBrowse = 'Drop an image or browse files';
  static const replacePhoto = 'Replace';
  static const preparingPhoto = 'Preparing photo…';
  static const uploadingPhoto = 'Uploading photo…';
  static const chooseAnotherPhoto = 'Choose another';
  static const dropImageHere = 'Drop the image here';
  static const onlyOneImage = 'Drop one image at a time.';
  static const cameraUnavailable = "Couldn't open the camera.";
  static const galleryUnavailable = "Couldn't open the photo picker.";
  static const waitForPhotos = 'Wait until the photos finish uploading.';
  static const photoFailed = "Couldn't add the photo";
  static const openPhoto = 'Open photo';
  static const photoWaitingUpload =
      'Saved on this device. Uploads when you are back online.';

  // Profile (S-8)
  static const personalInfo = 'Personal info';
  static const emailCantBeChanged = "Email can't be changed";
  static const phoneOptional = 'Phone (optional)';
  static const phoneHint = '+380 XX XXX XX XX';
  static const optional = 'Optional';
  static const saveChanges = 'Save changes';
  static const profileSaved = 'Profile saved';
  static const changePassword = 'Change password';
  static const currentPassword = 'Current password';
  static const newPassword = 'New password';
  static const confirmNewPassword = 'Confirm new password';
  static const updatePassword = 'Update password';
  static const passwordUpdated = 'Password updated';
  static const signOut = 'Sign out';
  static const nothingToSave = 'Nothing to save: no changes.';
  static const phoneInvalid = 'Enter a phone number, e.g. +380 67 123 45 67';
  static const newPasswordSameAsCurrent =
      'The new password must differ from the current one.';

  // Profile photo
  static const camera = 'Camera';
  static const gallery = 'Gallery';
  static const chooseSquareImage = 'Choose a square image for your profile.';
  static const dragImageHere = 'Drag an image here';
  static const browseFilesButton = 'Browse files…';
  static const photoUpdated = 'Profile photo updated';
  static const photoRemoved = 'Profile photo removed';

  // Validation
  static const nameRequired = 'Enter your name';
  static const nameTooLong = 'Name must be at most 50 characters';
  static const emailRequired = 'Enter your email';
  static const emailInvalid = 'Enter a valid email, e.g. name@example.com';
  static const passwordRequired = 'Enter a password';
  static const passwordTooShort = 'Password must be at least 8 characters';
  static const passwordSpaces = 'Password must not start or end with a space';
  static const confirmPasswordRequired = 'Repeat the password';
  static const passwordsDontMatch = 'Passwords do not match';

  // Errors
  static const unexpectedError = 'Something went wrong. Please try again.';

  // Appearance (theme mode, saved on the device)
  static const appearance = 'Appearance';
  static const appearanceHint =
      'Theme of the app on this device. "System" follows your OS setting.';
  static const themeSystem = 'System';
  static const themeLight = 'Light';
  static const themeDark = 'Dark';

  // Diagnostics (LR4: crash reporting check)
  static const diagnostics = 'Diagnostics';
  static const diagnosticsHint =
      'Send test reports to the crash reporting service.';
  static const sendTestError = 'Send test error';
  static const testErrorSent = 'Test error sent';
  static const testCrash = 'Crash the app';
  static const testCrashTitle = 'Crash the app?';
  static const testCrashMessage =
      'The app will close (Android) or report an uncaught error (Windows). '
      'Use it to check crash reporting.';
}
