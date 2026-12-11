const errorEmptyEmail = 'EMPTY_EMAIL';
const errorInvalidPassword = 'INVALID_PASSWORD';
const errorResourceNotFound = 'RESOURCE_NOT_FOUND';
const errorInvalidOtp = 'INVALID_OTP';
const errorExpiredOtp = 'EXPIRED_OTP';
const errorExceedThreshold = 'EXCEEDS_THRESHOLD';
const errorUsernameExists = 'USERNAME_ALREADY_EXISTS';
const errorInvalidPhone = 'INVALID_PHONE_NUMBER';
const errorResourceNotReady = 'RESOURCE_NOT_READY';
const errorSubjectNotFound = 'SUBJECT_NOT_FOUND';
const errorBadAuthentication = 'BAD_AUTHENTICATION';
const errorAuthenticationMissing = 'AUTHENTICATION_MISSING';
const errorNotAuthenticated = 'NOT_AUTHENTICATED';
const errorInvalidSessionToken = "INVALID_SESSION_TOKEN";
// Remote assistance: the cloud refuses a request made through a session that
// is past its time or no longer ACTIVE.
const errorRemoteSessionExpired = 'SESSION_EXPIRED';
const errorInvalidCredentials = 'invalid_credentials';
// JNAP Error
const errorJNAPUnauthorized = '_ErrorUnauthorized';
const errorAdminAccountLocked = 'ErrorAdminAccountLocked';
const errorAlreadyMaster = 'ErrorAlreadyMaster';
const errorInvalidResetCode = 'ErrorInvalidResetCode';
const errorConsecutiveInvalidResetCodeEntered =
    'ErrorConsecutiveInvalidResetCodeEntered';
const errorInvalidAdminPassword = 'ErrorInvalidAdminPassword';
const errorPasswordCheckDelayed = 'ErrorPasswordCheckDelayed';
const errorInvalidGateway = 'ErrorInvalidGateway';
const errorUnexpected = '_ErrorUnexpected';
const errorInvalidDestinationMACAddress = 'ErrorInvalidDestinationMACAddress';
const errorInvalidIPAddress = "ErrorInvalidIPAddress";
const errorInvalidPrimaryDNSServer = "ErrorInvalidPrimaryDNSServer";
const errorInvalidSecondaryDNSServer = "ErrorInvalidSecondaryDNSServer";
const errorInvalidTertiaryDNSServer = "ErrorInvalidTertiaryDNSServer";
const errorInvalidMACAddress = "ErrorInvalidMACAddress";
const errorInvalidInput = "_ErrorInvalidInput";
const errorInvalidServer = "ErrorInvalidServer";
const errorInvalidDestinationIpAddress = "ErrorInvalidDestinationIPAddress";
const errorMissingDestination = "ErrorMissingDestination";
const errorRuleOverlap = "ErrorRulesOverlap";
const errorGuestSSIDConflict = "ErrorGuestSSIDConflict";
// VPN
const errorVPNNotConnected = "ErrorVPNNotConnected";
const errorVPNUserAlreadyExists = "ErrorVPNUserAlreadyExists";
const errorVPNUserNotFound = "ErrorVPNUserNotFound";
// Scheduled reboot (ScheduledReboot2)
const errorLockedByServiceProvider = "ErrorLockedByServiceProvider";
const errorInvalidFrequency = "ErrorInvalidFrequency";
const errorInvalidTime = "ErrorInvalidTime";
const errorInvalidDaysOfWeek = "ErrorInvalidDaysOfWeek";
const errorInvalidDayOfWeek = "ErrorInvalidDayOfWeek";
const errorInvalidDayOfMonth = "ErrorInvalidDayOfMonth";
const errorNoServiceProviderSchedule = "ErrorNoServiceProviderSchedule";
const errorScheduledRebootUnavailable = "ErrorScheduledRebootUnavailable";

// JNAP retry list
const errorJNAPRetryList = [errorUnexpected];
