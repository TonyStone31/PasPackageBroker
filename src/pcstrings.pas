{ PasPackageBroker
  Copyright (C) 2026 Tony Stone
  SPDX-License-Identifier: 0BSD (the text is in the file LICENSE) }

unit pcStrings;
{$mode objfpc}{$H+}
interface

// The text of the engine and the command line, for translation.
resourcestring
  // pcCommon
  rsCannotCreateFileIn = 'Cannot create a file in %s';
  rsCannotCreateFolderIn = 'Cannot create a folder in %s';
  rsCannotCreate = 'Cannot create %s';
  rsAnotherChangesSettings = 'Another %s is changing the settings. Try again. Lock: %s';
  rsUnmatchedQuote = 'Unmatched quote in launch arguments';
  rsInvalidSettingsFile = 'Invalid settings file: %s';
  rsFileExceedsSizeCap = 'File exceeds size cap: %s';
  rsCannotCreateFolderFor = 'Cannot create folder for %s';
  rsCannotReplace = 'Cannot replace %s';
  rsInvalidNumericVersion = 'Invalid numeric version: %s';
  rsUnsafeRelativePath = 'Unsafe relative path: %s';
  rsControlCharacterInPath = 'Control character in path';
  rsUnsafePathComponent = 'Unsafe path component: %s';
  rsReservedDeviceName = 'Reserved device name in path: %s';
  rsUnsafeFolderName = 'Unsafe folder name: %s';
  rsSymbolicLinkInStorage = 'Symbolic link in storage path: %s';
  rsLinkInStorage = 'Link in storage path: %s';
  rsCannotDelete = 'Cannot delete %s';
  rsCannotRemove = 'Cannot remove %s';
  rsCannotMakeJobObject = 'Cannot make a job object to hold %s: %s';
  rsCannotHoldInJobObject = 'Cannot hold %s in a job object, so it was not run: %s';
  // The one who blocks or removes a file, passed as the first %s of rsBlockedMayCarryMalware and the like.
  rsAntivirusWindows = 'Windows Defender (or your antivirus)';
  rsAntivirusOther = 'Your antivirus or another program';
  rsBlockedMayCarryMalware = '%s blocked %s: it may carry malware.';
  rsProtectionHistory = 'Windows Security names what it found under Protection history.';

  // pcIndex
  rsDownloadExceedsSizeCap = 'Download exceeds size cap';
  rsOnlyHttpUrls = 'Only HTTP and HTTPS URLs are supported';
  rsRefusedHttpsToHttp = 'Refused: the https address sends the request on to an http address, %s';
  rsKindRunAndDesignTime = 'run and design time';
  rsKindDesignTime = 'design time';
  rsKindRunTimeOnly = 'run time only';
  rsKindRunTime = 'run time';
  rsPrivateSiteNotHttps = '%s is not https. Use it for testing only: what it sends and a token sent to it are not protected.';
  rsPublicSiteNotHttps = '%s is not https. Anyone on the network between here and the site can change what it offers. ' +
    'No token is stored for it and no report is sent to it.';
  rsTokenOnlyForHttps = 'A token is stored only for an https site. %s is not one.';
  rsSiteMustBeHttpUrl = 'Site must be an HTTP or HTTPS URL without a query or fragment';
  rsInvalidSiteSettings = 'Invalid site settings';
  rsNotASigningKey = 'A signing key is the base64 text of 32 bytes. This is not one: %s';
  rsSigningKeyNotAsked = '%s could not be asked for its signing key: %s';
  rsNoSigningKeyServed = '%s serves no signing key, so its index cannot be checked.';
  rsSigningKeyNotSent = '%s did not send its signing key: HTTP %d.';
  rsSigningKeyNotOne = 'What %s sends as its signing key is not one.';
  rsNotReviewedMark = '(not reviewed)';
  rsNameListPair = '%s and %s';
  rsNameListNext = '%s, %s';
  rsMonthJan = 'Jan';
  rsMonthFeb = 'Feb';
  rsMonthMar = 'Mar';
  rsMonthApr = 'Apr';
  rsMonthMay = 'May';
  rsMonthJun = 'Jun';
  rsMonthJul = 'Jul';
  rsMonthAug = 'Aug';
  rsMonthSep = 'Sep';
  rsMonthOct = 'Oct';
  rsMonthNov = 'Nov';
  rsMonthDec = 'Dec';
  // Day, month, year.
  rsScanDate = '%d %s %d';
  rsScanFoundMalware = '%s reported known malware in it.';
  rsScannedCleanOn = 'Scanned by %s on %s: no known malware found.';
  rsScannedClean = 'Scanned by %s: no known malware found.';
  rsScanIncomplete = '%s could not scan it fully.';
  rsNotScannedYet = 'Not scanned yet.';
  rsContainsOneProgramFile = 'Contains 1 program file.';
  rsContainsOneProgramFileNamed = 'Contains 1 program file (%s).';
  rsContainsProgramFiles = 'Contains %d program files.';
  rsContainsProgramFilesNamed = 'Contains %d program files (%s).';
  rsContainsProgramFilesFirst = 'Contains %d program files (%s, ...).';
  rsBuiltOnOneReport = 'built on %s (1 report)';
  rsBuiltOnReports = 'built on %s (%d reports)';
  rsFailedOnOneReport = 'failed on %s (1 report)';
  rsFailedOnReports = 'failed on %s (%d reports)';
  rsReadmeRequestFailed = 'README request failed: HTTP %d';
  rsReadmeNotJSON = 'The site sent a README answer that is not JSON';
  rsReadmeNotJSONObject = 'The site sent a README answer that is not a JSON object';
  rsControlInPackageName = 'Control character in a package name';
  rsControlInDependencyName = 'Control character in a dependency name';
  rsControlInKey = 'Control character in the key';
  rsControlInName = 'Control character in the name';
  rsControlInTag = 'Control character in the tag';
  rsControlInArchiveAddress = 'Control character in the archive address';
  rsControlInUpstreamAddress = 'Control character in the code host''s archive address';
  rsControlInRelease = 'Control character in the release';
  rsInvalidPackage = 'Invalid package';
  rsPackageNeedsNameAndFile = 'Package needs name and file';
  rsPathSeparatorInPackageName = 'Path separator in a package name';
  rsPackageFileMustBeLpk = 'Package file must end in .lpk';
  rsInvalidPackageKind = 'Invalid package kind';
  rsInvalidDependency = 'Invalid dependency';
  rsDependencyNeedsName = 'Dependency needs a name';
  rsPathSeparatorInDependencyName = 'Path separator in a dependency name';
  rsEntryNeedsKeyAndName = 'Entry needs key and name';
  rsDuplicateCatalogEntry = 'Duplicate catalog entry: %s';
  rsCommitNotHex = 'The commit is missing or not hexadecimal';
  rsNoArchiveChecksum = 'The site has no checksum of its archive yet';
  rsChecksumMalformed = 'The SHA-256 is malformed';
  rsIndexExceedsSizeCap = 'Index exceeds size cap';
  rsIndexNotJSONObject = 'Index must be a JSON object';
  rsCatalogFormatTooNew = 'Unsupported catalog format above 1. Upgrade %s.';
  rsCatalogFormatMustBe1 = 'Catalog format must be 1';
  rsCatalogHasNoEntries = 'Catalog has no entries array';
  rsInvalidCatalogEntry = 'Invalid catalog entry';
  // %s is the name of a site route: releases, units.
  rsRouteRequestFailed = 'The %s request failed: HTTP %d';
  rsRouteAnswerNotJSON = 'The site sent a %s answer that is not JSON';
  rsNoNumberForReleases = 'The index gives no number for %s, so its releases cannot be asked for.';
  rsReleasesNotJSONObject = 'The site sent a releases answer that is not a JSON object';
  rsNoArchiveDataForRelease = 'The site has no archive data for release %s of %s, so it cannot be installed from the catalog.';
  rsUnitsNotJSONArray = 'The site sent a units answer that is not a JSON array';
  rsInvalidCache = 'Invalid cache';
  rsSavedIndexNotSigned = 'The saved index of %s does not carry the signature of the key kept for it, so it is not used. It is read again in full at the next refresh.';
  rsIndexStale = 'The index of %s is stale: its time ran out. The site has not signed a newer one, or something on the way holds it back.';
  rsSavedIndexStale = 'The index of %s is stale: the saved copy is past its time. A refresh reads a new one.';
  rsSavedIndexUsed = '%s The new index was refused. The saved index, checked when it was saved, stays in use for installs.';
  rsSavedIndexLeftOut = 'The saved index is not used.';
  rsIndexWithoutExpiry = 'The index from %s has no valid expiry time ("expires"), so it is refused.';
  // The problem, the command name, the site.
  rsSiteNeedsKey = '%s An index is used only with the signature of its site''s key. A local or private catalog without a key can be allowed in ' +
    'the site''s settings (Sites in the window, or "%s site add %s --allow-unsigned").';
  rsIndexUsedUnsignedAllowed = 'The index of %s is used without a signature check: its settings allow the site without a signing key.';
  rsAnswerSignatureMismatch = 'The %s answer from %s does not carry the signature of the key kept for it (%s), so nothing of it is used.';
  rsAnswerWithoutKey = 'No signing key is kept for %1:s, so its %0:s answer cannot be checked and is not used. A refresh asks for the key.';
  rsCompressedAnswerBroken = 'The site sent a compressed answer that cannot be unpacked.';
  rsUnpackedAnswerTooLarge = 'The site sent a compressed answer that unpacks to more than the size cap.';
  rsAnswerEncodingUnknown = 'The site sent an answer in an encoding this program does not read: %s';
  rsNothingListedFromSite = '%s Nothing from that site is listed.';
  rsNotModifiedWithoutCache = 'Server returned 304 without a cached index';
  rsIndexRequestFailed = 'Index request failed: HTTP %d';
  rsIndexNotSignedByServedKey = 'The index from %s does not carry the signature of the key it serves (%s), so the key is not kept.';
  rsKeptSigningKey = 'Kept the signing key of %s: %s. Every index it sends from now on must be signed with this key.';
  rsIndexSignatureMissing = 'The signature of the index from %s does not match the key kept for it: the site sent no signature.';
  rsIndexSignatureMismatch = 'The signature of the index from %s does not match the key kept for it (%s).';
  rsPackageNotFound = 'Package not found: %s';
  rsEntriesAnswerTo = '%d entries answer to %s:';
  rsAndOneMoreEntry = '  and 1 more';
  rsAndMoreEntries = '  and %d more';
  // Name, key, stars, site.
  rsAnswerLineReviewed = '  %s  %s  %d stars  reviewed  [%s]';
  rsAnswerLineNotReviewed = '  %s  %s  %d stars  not reviewed  [%s]';
  rsNameTheOneByKey = 'Name the one you mean by its key, for example: %s';
  rsAmbiguousDependency = 'Ambiguous dependency across entries: %s';

  // pcResolve
  // Why one project was taken for a requirement: each completes "because ...".
  rsWhyReviewedSameSite = 'it is a reviewed entry of the same site';
  rsWhyReviewed = 'it is a reviewed entry';
  rsWhySameSite = 'it is an entry of the same site';
  rsWhyDoesNotFail = 'it does not fail with this installation';
  rsWhyNamedForPackage = 'the project is named for the package';
  rsWhyMostStars = 'it has the most stars';
  rsWhyWorksHere = 'it works with this installation';
  rsWhyMostUsed = 'it is the most used';
  rsWhyNothingElse = 'nothing else tells the copies apart';
  rsWhyYouNamedIt = 'you named it';
  rsWhyYouChoseIt = 'you chose it before';
  rsWhySiteHome = 'the site names it the package''s home';
  rsWhyHomeMissing = 'the site names %s its home, and the index here does not have it';
  rsWhyNoHome = 'the site decided the package has no home';
  rsWhyHomeUndecided = 'the site has not decided which project is the package''s home';
  rsWhyNoOtherProject = 'no other project carries it';
  rsWhyFirstUsable = 'it is the first in the usual order whose own requirements can be met';
  rsWhyOnlyReviewed = 'it is reviewed and the others are not';
  rsWhyOthersFail = 'the others fail with this installation';
  rsWhyNamedForIt = 'the project is named for it';
  rsWhyMostStarsByFar = 'it has the most stars by far';
  rsNoEntryWithKeyCarries = 'No entry with the key %s carries %s at %s or newer.';
  rsDependencyCycle = 'Dependency cycle at %s';
  rsConflictingProviders = 'Conflicting providers for %s';
  rsMissingDependency = 'Missing dependency: %s (minimum %s)';
  rsNoInstallablePackages = 'Entry has no installable packages: %s';
  rsReleaseHoldsNoneInUse = 'The release of %s holds none of the packages in use: %s';

  // pcReport
  rsInvalidResultsFile = 'Invalid results file: %s';
  rsNoMessageStatus = 'no message (HTTP %d)';
  // The site's own words, then the status.
  rsSiteWordsStatus = '%s (HTTP %d)';
  rsReportKeptNoId = 'Report kept for later: %s. The index gives no id for this entry. Run refresh and install again.';
  rsNothingSentNotHttps = 'Nothing was sent to %s: a token is sent only to an https site.';
  rsNoApiToken = 'No API token is stored for %s. Nothing was sent. Store your token with: %s site token %s <token>';
  rsReportSaved = 'Report saved: %s';
  rsReportKeptSiteAnswered = 'Report kept for later: %s. The site answered: %s';
  rsReportKeptError = 'Report kept for later: %s. %s';

  // pcBuilds
  rsNoLazbuildIn = 'No lazbuild in %s';
  rsNoSuchFile = 'No such file: %s';
  rsNoInstallDirectoryIn = 'No InstallDirectory in %s';
  rsNoLazarusFolderIn = 'No lazarus folder in %s';

  // pcStore
  rsExpandedZipExceedsDeclared = 'Expanded ZIP size exceeds declared size';
  rsExpandedZipExceedsCap = 'Expanded ZIP exceeds size cap';
  rsZipSpecialFile = 'ZIP contains a special file: %s';
  rsZipSingleTopFolder = 'ZIP must have a single top folder';
  rsZipReservedManifest = 'ZIP contains reserved manifest name';
  rsZipEntryDiffers = 'ZIP entry differs from the central directory';
  rsCannotCreateFolder = 'Cannot create folder';
  rsFileTakenAwayWhileWritten = 'A file was taken away while it was written: %s';
  rsArchiveFileTakenAwayWhileWritten = 'A file of the archive was taken away while it was written.';
  rsFileGoneAfterUnpacking = 'A file was gone right after it was unpacked: %s. An antivirus may have removed it.';
  rsFileNotOpenedAfterUnpacking = 'A file cannot be opened right after it was unpacked: %s: %s';
  rsUnpackedSizeUnreadable = 'The size of an unpacked file cannot be read: %s';
  rsUnpackedSizeDiffers = 'An unpacked file has %d bytes where the archive says %d: %s. ' + 'The archive may be damaged, or another program changed the file.';
  rsExtractionFolderExists = 'Extraction folder already exists';
  rsZipDeclaresTooMany = 'The ZIP declares %d entries, more than %d';
  rsInvalidZipEntryCount = 'Invalid ZIP entry count';
  rsZipNoTopFolder = 'ZIP has no top folder';
  rsDuplicateZipPath = 'Duplicate ZIP path: %s';
  rsArchiveHoldsLink = 'The archive holds a link, which is not unpacked: %s. Nothing was installed.';
  rsCannotCreateExtractionFolder = 'Cannot create extraction folder';
  // The first %s is who did it: AntivirusName.
  rsBlockedArchiveAfterDownload = '%s blocked or removed the archive of %s right after it was downloaded: it may carry malware. ' + 'Nothing was installed.';
  rsBlockedFileWhileUnpacking = '%s blocked or removed %s from %s while unpacking: it may carry malware. Nothing was installed.';
  rsBlockedArchiveFileWhileUnpacking = '%s blocked or removed a file of the archive from %s while unpacking: it may carry malware. ' + 'Nothing was installed.';
  rsArchiveGoneAfterDownload = 'The archive of %s was gone right after it was downloaded. An antivirus may have removed it. ' + 'Nothing was installed.';
  rsSHA256MismatchFor = 'SHA-256 mismatch for %s';
  rsFoldersNestedTooDeeply = 'Folders nested too deeply in %s';
  rsFolderHoldsReservedManifest = 'The folder holds the reserved manifest name';
  rsTooManyFilesIn = 'Too many files in %s';
  rsFolderExceedsSizeCap = 'The folder exceeds the size cap';
  rsPackageNoUsableName = 'the package has no usable name';
  rsPinnedCommitTooShort = 'Pinned commit must have at least 12 hex digits';
  rsInvalidPinnedCommit = 'Invalid pinned commit';
  rsInvalidArchiveSize = 'Invalid archive size';
  rsInvalidSHA256 = 'Invalid SHA-256';
  rsInvalidManifest = 'Invalid manifest';
  rsFolderOfOtherEntry = 'Existing folder belongs to a different entry or archive: %s';
  rsSiteCopyFallback = 'The site''s copy of %s could not be had (%s). Fetching %s from its code host instead.';
  rsArchiveRequestFailed = 'Archive request failed: HTTP %d';
  rsArchiveNotFetched = 'The archive of %s could not be fetched: %s';
  rsArchiveSizeMismatch = 'Archive size mismatch for %s';
  rsGotArchive = 'Got %s: %d bytes, the SHA-256 is right, unpacked.';
  rsCannotPublishFolder = 'Cannot publish package folder: %s';
  rsControlCharInSource = 'Control character in the source';
  rsNoSuchFileOrFolder = 'No such file or folder: %s';
  rsFetchAddress = 'Fetch %s';
  rsSHA256Line = 'SHA-256 %s';
  rsUnmappedSearchPath = 'Unmapped search path in %s: %s';
  rsInvalidCompilerSearchPath = 'Invalid compiler search path';
  rsSearchPathLeavesFolder = 'Compiler search path leaves package folder: %s';
  rsRefusedOptionReadsFile = 'Refused: %s has the compiler option %s, which reads more options from a file.';
  rsRefusedOptionNamesTool = 'Refused: %s has the compiler option %s, which names the folder or program of a tool the compiler runs.';
  rsRefusedOptionNamesOutput = 'Refused: %s has the compiler option %s, which names a file the compiler writes.';
  rsRefusedOptionWritesOutside = 'Refused: %s has the compiler option %s, which writes compiled files outside the package folder.';
  rsRefusedBeforeCommandControls = 'Refused: the build command run before compiling in %s holds control characters: %s';
  rsRefusedAfterCommandControls = 'Refused: the build command run after compiling in %s holds control characters: %s';
  rsRefusedCompilerControls = 'Refused: the compiler program in %s holds control characters: %s';
  rsRefusedMacrosControls = 'Refused: the build macros in %s holds control characters: %s';
  rsRefusedOptionsControls = 'Refused: the compiler options in %s holds control characters: %s';
  rsRefusedOutputOutside = 'Refused: %s writes compiled files outside the package folder: %s';
  rsRefusedRequiredOutside = 'Refused: %s requires a package file outside its own folder: %s';
  rsAddToFpcCfg = 'Add this line to fpc.cfg:';
  rsCannotCreatePackagesRoot = 'Cannot create packages root';
  rsLeftOut = 'Left out: %s';

  // pcCare
  rsSizeBytes = '%d bytes';
  rsSizeKB = '%s KB';
  rsSizeMB = '%s MB';
  rsSizeGB = '%s GB';
  rsRemoveLeftoverFile = 'Remove leftover file: %s (%s)';
  rsRemoveLeftoverDownload = 'Remove leftover download: %s (%s)';
  rsRemoveLeftoverStaging = 'Remove leftover staging folder: %s (%s)';
  rsRemoveRollbackRelease = 'Remove release kept for a rollback: %s (%s)';
  rsRemoveUnusedRelease = 'Remove unused release: %s (%s)';
  rsRemoveCachedIndex = 'Remove cached index of a site that is gone: %s (%s)';
  rsRemoveStaleLockOfGone = 'Remove stale lock: %s (process %d is gone)';
  rsPackageLockHeldBy = 'The package lock is held by process %d: %s';
  rsPackageLockHeld = 'The package lock is held: %s';
  rsRemoveStaleLock = 'Remove stale lock: %s';
  rsKeepLinkedRelease = 'Keep %s: a Lazarus build still links to these files.';
  rsRemoveKeptAnswers = 'Remove %d kept answers about programs that are gone.';
  rsNothingToRemove = 'Nothing to remove.';
  rsWouldFree = 'Would free %s.';
  rsFreed = 'Freed %s.';
  rsFolderNotMadeYet = '%s is not made yet. It is made when first needed.';
  rsFolderNotWritable = '%s cannot be written.';
  rsGiveWriteAccessFolder = 'Give yourself write access to that folder.';
  rsFolderWritableByAll = '%s can be written by every user of this computer.';
  rsRunCommand = 'Run: %s';
  rsFolderWritable = '%s can be written.';
  rsFileNotReadable = '%s cannot be read.';
  rsSettingsReadableByOthers = '%s can be read by other users. It can hold site tokens.';
  rsSettingsReadableByYou = '%s is readable by you only.';
  rsSettingsAccessListYou = '%s is there. Its access list is set to you alone each time it is written.';
  rsNoSiteConfigured = 'No catalog site is configured.';
  rsAddSiteWith = 'Add one with: %s site add <url>';
  rsSiteNotHttps = 'The site is not https.';
  rsSiteUsedWithoutKey = 'Its index is used without a signature check: its settings allow it without a signing key.';
  rsSiteHasNoKeyYet = 'No signing key is kept for it, so its index is not used until a refresh keeps the key it serves.';
  rsUseForTestingOnly = 'Use it for testing only.';
  rsIndexNeverRead = 'Its index was never read.';
  rsRunRefresh = 'Run: %s refresh';
  rsIndexFromToday = 'The saved index is from today.';
  rsIndexOneDayOld = 'The saved index is 1 day old.';
  rsIndexDaysOld = 'The saved index is %d days old.';
  rsSiteAnswersIndexCurrent = 'The site answers. The saved index is current.';
  rsSiteAnswersCertIndexCurrent = 'The site answers and its certificate is accepted. The saved index is current.';
  rsSiteAnsweredHTTP = 'The site answered HTTP %d for its index.';
  rsCheckAddressWith = 'Check the address with: %s site list';
  rsSiteSendsNoIndex = 'The site answers, but what it sends is not a catalog index.';
  rsCheckAddress = 'Check the address.';
  rsSiteIndexFormat = 'The site sends index format %d. This program reads format 1.';
  rsUpgradeProduct = 'Upgrade %s.';
  rsSiteAnswersNewerIndex = 'The site answers. Index format 1. A newer index is there.';
  rsSiteAnswersCertNewerIndex = 'The site answers and its certificate is accepted. Index format 1. A newer index is there.';
  rsSecureConnectionFailed = 'The secure connection failed: %s';
  rsCheckDateAndCertificates = 'Check the date of this computer and its certificate store.';
  rsSiteUnreachable = 'The site cannot be reached: %s';
  rsCheckNetworkAndAddress = 'Check the network and the address.';
  rsNoBuildFound = 'No Lazarus build or compiler was found.';
  rsAddBuildWith = 'Add one with: %s builds add --lazarus <dir>';
  // %s after found: is where the build was found, a code such as "PATH".
  rsCompilerFoundVersionUnknown = 'Compiler, found: %s. Its version is not known until it is used.';
  rsCompilerFound = 'Compiler %s, found: %s.';
  rsLazarusInFound = 'Lazarus in %s, found: %s.';
  rsLazarusVersionUnknown = 'Lazarus version not known until it is used.';
  rsLazarusVersion = 'Lazarus %s.';
  rsCompilerVersionUnknown = 'Compiler version not known until it is used.';
  rsFPCVersion = 'FPC %s.';
  rsBuildHasNoLazbuild = 'It has no lazbuild.';
  rsBuildLinkNoLazbuild = 'Packages cannot be linked into it. Build lazbuild there, or remove the build.';
  rsConfigFolderNotThere = 'Its config folder %s is not there yet.';
  rsStartLazarusOnce = 'Start that Lazarus once, or lazbuild makes the folder.';
  rsConfigFolderNotWritable = 'Its config folder %s cannot be written.';
  rsLinksKeptWriteAccess = 'Package links are kept there. Give yourself write access.';
  rsBuildReady = 'lazbuild is there and the config folder can be written.';
  rsProcessWorksOnPackages = 'Process %d is working on the packages.';
  rsWaitForIt = 'Wait for it to finish.';
  rsLockOfGoneProcess = 'A lock was left by process %d, which is gone.';
  rsRunClean = 'Run: %s clean';
  rsLockWithoutOwner = 'A lock without an owner lies in %s.';
  rsRemoveLockFolder = 'Remove that folder after making sure no %s is running.';
  rsNoPackageLock = 'No package lock is held.';
  rsSettingsLockAge = 'A settings lock is %d seconds old.';
  rsOneResultUnsent = '1 result is kept and not sent.';
  rsResultsUnsent = '%d results are kept and not sent.';
  rsSendThemWith = 'Send them with: %s report';
  rsNoResultWaits = 'No result waits to be sent.';
  rsInstalledReleaseWithdrawn = 'Release %s is installed and was withdrawn by its site: %s';
  rsInstalledNoLongerOffered = 'It is installed and no longer offered by its site.';
  rsNothingWithdrawn = 'Nothing installed is withdrawn or removed, by the saved indexes.';

  // pcPortfolio
  rsPortfolioExists = 'There is a portfolio file already: %s';
  rsNoPortfolioFile = 'No portfolio file: %s. Make one with: %s';
  rsPortfolioNotJSON = 'The portfolio file is not JSON: %s';
  rsPortfolioNotObject = 'The portfolio file must be a JSON object: %s';
  rsPortfolioNewerFormat = 'The portfolio file has a newer format. Upgrade %s.';
  rsPortfolioFormatMustBe = 'The portfolio file format must be %d';
  rsPortfolioNoPackagesArray = 'The portfolio file has no packages array';
  // A fault of one package of a portfolio file: the file, then the package's number.
  rsPortfolioPackageNotObject = 'Portfolio file %s, package %d: not an object';
  rsPortfolioPackageNeedsKey = 'Portfolio file %s, package %d: needs key and name';
  rsPortfolioPackageControl = 'Portfolio file %s, package %d: control character in a name or address';
  rsPortfolioPackageCommit = 'Portfolio file %s, package %d: the commit is missing or not hexadecimal';
  rsPortfolioPackageSHA = 'Portfolio file %s, package %d: the SHA-256 is missing or malformed';
  rsPortfolioPackageSize = 'Portfolio file %s, package %d: the size is missing';
  rsPortfolioPackageZip = 'Portfolio file %s, package %d: the zip address is missing';
  rsPortfolioPackageNoPackages = 'Portfolio file %s, package %d: no packages';
  rsRecordedApplication = 'Requirement %s: only applications carry it, and their package files are mostly copies. ' +
    'Recorded %s (%s), the first in the usual order. Check that it is the one you want.';
  rsRecordedUnreviewed = 'Requirement %s: only projects their site has not reviewed carry it. ' +
    'Recorded %s (%s), the first in the usual order; installing the portfolio asks before it is fetched.';
  rsRecordedWithoutHome = 'Requirement %s: recorded %s (%s), the first in the usual order, because %s. Check that it is the one you want: ' +
    'the portfolio installs it without asking.';
  rsRecordedFromOneOther = 'Requirement %s: recorded from %s (%s); 1 other project carries a copy';
  rsRecordedFromOthers = 'Requirement %s: recorded from %s (%s); %d other projects carry a copy';
  rsWithdrawnNotRecorded = 'Release %s of %s was withdrawn by its site: %s It was not recorded.';
  rsNoteNotReviewed = 'Note: %s is not reviewed by its site.';
  // Name, tag, commit and portfolio file.
  rsRecordedIn = 'Recorded %s %s %s in %s';
  rsPortfolioNamesNoPackage = 'The portfolio file names no package: %s';
  rsYourCompiler = 'your compiler';
  rsNoPackages = 'No packages.';
  // The summary of a portfolio check: "3 packages: 1 works with Lazarus 4.0, 2 not tested."
  rsSummaryOnePackage = '1 package: %s.';
  rsSummaryPackages = '%d packages: %s.';
  // The first part of the summary names the installation; the later parts follow it.
  rsSummaryOneWorksWith = '1 works with %s';
  rsSummaryWorkWith = '%d work with %s';
  rsSummaryNotTestedWith = '%d not tested with %s';
  rsSummaryOneFailsWith = '1 fails with %s';
  rsSummaryFailWith = '%d fail with %s';
  rsSummaryNotTested = '%d not tested';
  rsSummaryOneFails = '1 fails';
  rsSummaryFail = '%d fail';
  rsSummaryListItem = '%s, %s';
  // How a release of a portfolio stands with the installation, shown beside it.
  rsInstalledIs = 'installed is %s %s';
  rsNoReasonGiven = 'no reason given';
  rsWithdrawnBySite = 'withdrawn by its site: %s';
  rsNotLinked = 'not linked: %s';
  rsNotInstalled = 'not installed';
  rsNotTestedWithYours = 'not tested with yours';
  rsWorksWithYours = 'works with yours';
  rsFailsWithYours = 'fails with yours';
  rsNewestWorksWithYours = 'this version not tested; newest works with yours';
  rsNewestFailsWithYours = 'this version not tested; newest fails with yours';
  // A package recorded under the name of another one: the package, then that name.
  rsPackageOfEntry = '%s of %s';

  // pcEngine
  rsCountInstallsValues = '%s is on, off or ask';
  rsNoSitesConfigured = 'No sites configured. Use %s.';
  rsGetWithSavedETag = 'GET %s with the ETag of the saved copy';
  rsGetNoSavedCopy = 'GET %s, no saved copy yet';
  rsGetSavedNotChecked = 'GET %s in full: the saved copy is not checked against a kept key';
  rsBlockedWhileLazbuild = '%s blocked a program while lazbuild worked on %s: it may carry malware.';
  rsLazbuildFailedWith = 'lazbuild failed with exit code %d: %s';
  rsLazbuildFailedOutput = 'lazbuild failed with exit code %d:%s%s';
  rsTookOverLock = 'Took over the package lock of a program that has stopped (process %d).';
  rsLockExistsProcess = 'Package operation lock exists: %s. Process %d is working on the packages.';
  rsLockExists = 'Package operation lock exists: %s. Remove it only after the other operation has stopped.';
  rsCouldNotRemoveLock = 'Could not remove operation lock: %s';
  rsPackageFileUnreadable = 'The package file of %s cannot be read: %s: %s';
  rsRequiredPackageFileUnreadable = 'The package file that %s requires cannot be read: %s: %s';
  rsPlannedRequirementUnreadable = 'A package file that a planned package requires cannot be read: %s: %s';
  rsSkippedUnreadablePackageFile = 'Skipped a package file that could not be read: %s';
  rsBuildCommandsCheckedLater = 'Build commands inside package files are checked after the download.';
  rsOneBuildCommandCompilerOnly = 'The package files name 1 build command. A compiler-only install never runs it.';
  rsBuildCommandsCompilerOnly = 'The package files name %d build commands. A compiler-only install never runs them.';
  rsBuildCommandBefore = 'Build command in %s, run before compiling (%s): %s';
  rsBuildCommandAfter = 'Build command in %s, run after compiling (%s): %s';
  rsCompilerProgramNamed = 'Compiler program named by %s, run in place of the compiler (%s): %s';
  rsBuildMacros = 'Build macros in %s, which can add compiler options (%s): %s';
  rsCompilerOptionsIn = 'Compiler options in %s (%s): %s';
  rsNothingCompiledNow = 'Nothing is compiled now. Lazarus runs these commands when it compiles the package.';
  rsBuildCommandsNotAllowed = 'The build commands were not allowed, so nothing was linked or compiled. Allow them with %s.';
  // Why a source needs permission; they complete "X is ...".
  rsReasonNotReviewed = 'not reviewed by its site';
  rsReasonNotReviewedOneProgram = 'not reviewed by its site, contains 1 program file';
  rsReasonNotReviewedPrograms = 'not reviewed by its site, contains %d program files';
  rsReasonOtherSite = 'from another site';
  rsReasonOtherSiteOneProgram = 'from another site, contains 1 program file';
  rsReasonOtherSitePrograms = 'from another site, contains %d program files';
  rsReasonNotReviewedOtherSite = 'not reviewed by its site, from another site';
  rsReasonNotReviewedOtherSiteOneProgram = 'not reviewed by its site, from another site, contains 1 program file';
  rsReasonNotReviewedOtherSitePrograms = 'not reviewed by its site, from another site, contains %d program files';
  rsEntryIs = '%s is %s [%s]';
  rsDependencyIs = 'The dependency %s is %s [%s]';
  rsSourcesNotAllowed = 'Entries that are not reviewed or come from another site were not allowed, so nothing was fetched. Allow them with %s.';
  rsCompileNeedsBuild = '%s and %s require a Lazarus build';
  rsChooseBuildOrFpc = 'Choose a Lazarus build or use %s';
  rsRequirementNotOffered = 'Requirement %s: %s (%s) is not offered, as %s';
  rsRequirementTakingFirst = 'Requirement %s: only projects their site has not reviewed carry it. Taking %s (%s), the first in the usual order ' +
    'because %s, since packages that are not reviewed are allowed%s.';
  // The fields of one row in a list of projects to choose from.
  rsFieldBuildsHere = 'builds with this installation';
  rsFieldFailsHere = 'fails with this installation';
  rsFieldNotTested = 'not tested';
  rsFieldNotTestedHere = 'not tested with this installation';
  rsFieldStars = '%d stars';
  rsFieldNamedForPackage = 'named for the package';
  rsFieldCarriesCopy = 'carries a copy';
  rsFieldApplication = 'an application';
  rsFieldOneProgramFile = 'contains 1 program file';
  rsFieldProgramFiles = 'contains %d program files';
  rsFieldFirstInOrder = '(first in the usual order)';
  rsRequirementOnlyAppsAsk = 'Requirement %s: only applications carry it. An install asks which one to take:%s';
  rsRequirementOnlyUnreviewedAsk = 'Requirement %s: only projects their site has not reviewed carry it. An install asks which one to take:%s';
  rsOnlyAppsCarryNothingFetched = 'Only applications carry %s, which %s needs, and their package files are mostly copies of other projects''. ' +
    'Nothing was fetched or linked. The projects:%s';
  rsOnlyUnreviewedCarryNothingFetched = 'Only projects their site has not reviewed carry %s, which %s needs. Nothing was fetched or linked. The projects:%s';
  rsRequirementHomeMissingAsk = 'Requirement %s: the site names %s its home, and the index here does not have it. An install asks which copy to take:%s';
  rsRequirementNoHomeAsk = 'Requirement %s: the site decided it has no home, so no project is taken by itself. An install asks which one to take:%s';
  rsRequirementUndecidedAsk = 'Requirement %s: the site has not decided which project is its home. An install asks which one to take:%s';
  rsHomeMissingNothingFetched = 'The site names %s the home of %s, which %s needs, and the index here does not have it. No copy is taken without your ' +
    'choice. Nothing was fetched or linked. The projects that carry a copy:%s';
  rsNoHomeNothingFetched = 'The site decided that %s, which %s needs, has no home, so no project is taken without your choice. Nothing was fetched ' +
    'or linked. The projects:%s';
  rsHomeUndecidedNothingFetched = 'The site has not decided which project is the home of %s, which %s needs, so none is taken without your choice. ' +
    'Nothing was fetched or linked. The projects:%s';
  rsNameOneProvider = 'Name one with %s, for example %s. The choice is kept for this installation.';
  rsNameOneProviderOrFirst = 'Name one with %s, for example %s, or take the first with %s. The choice is kept for this installation.';
  rsChooseOneOfThem = 'Choose one of them.';
  rsNoProjectChosen = 'No project was chosen for %s, so nothing was fetched or linked.';
  rsNoListedProjectChosen = 'No project of the list was chosen for %s, so nothing was fetched or linked.';
  rsRequirementYouChose = 'Requirement %s: you chose %s. It is kept for this installation.';
  rsRequirementComesWith = 'Requirement %s: comes with %s.';
  rsRequirementFromReviewed = 'Requirement %s: from %s (%s), reviewed by its site.';
  rsRequirementFromReviewedOneOther = 'Requirement %s: from %s (%s), reviewed by its site; 1 other project carries a copy.';
  rsRequirementFromReviewedOthers = 'Requirement %s: from %s (%s), reviewed by its site; %d other projects carry a copy.';
  rsRequirementFromUnreviewed = 'Requirement %s: from %s (%s), not reviewed by its site.';
  rsRequirementFromUnreviewedOneOther = 'Requirement %s: from %s (%s), not reviewed by its site; 1 other project carries a copy.';
  rsRequirementFromUnreviewedOthers = 'Requirement %s: from %s (%s), not reviewed by its site; %d other projects carry a copy.';
  rsYouNamedIt = 'You named it.';
  rsYouChoseItBefore = 'You chose it for this installation before.';
  rsChosenBecause = 'Chosen because %s.';
  rsNameAnotherProvider = 'Name another with %s';
  rsRequirementsPresent = 'Requirements this installation has already: %s.';
  rsAlreadyInLazarus = '%s is already in this Lazarus, from %s: used as it is.';
  rsShipsWithLazarus = '%s ships with this Lazarus. The catalog''s copy is not linked in its place.';
  rsLazarusHasLink = 'This Lazarus already has %s %s from %s. The catalog''s copy would take the place of that link.';
  rsLeftLinked = 'Left as it is: %s stays linked from %s.';
  rsReplaceLinksWould = '%s would link the catalog''s copy.';
  rsWithdrawnInstalledAnyway = 'Warning: release %s of %s was withdrawn by its site (%s). Installed because it was allowed.';
  rsWithdrawnRefusedWhenRun = 'Refused when run: release %s of %s was withdrawn by its site (%s).';
  rsWithdrawnNothingInstalled = 'Release %s of %s was withdrawn by its site: %s Nothing was installed.';
  rsRefreshOrSeeVersions = 'Run %s and install again for a newer release, or see: %s';
  // %0:s is the project, %1:s the site.
  rsExpiredInstalledAnyway = 'Warning: the index of %1:s that offers %0:s is past its expiry time. Installed because that was allowed.';
  rsExpiredRefusedWhenRun = 'Refused when run: the index of %1:s that offers %0:s is past its expiry time.';
  rsExpiredNothingInstalled = 'The index of %s is past its expiry time, so %s is not installed from it. Nothing was installed.';
  rsRefreshOrAllowExpired = 'Run %s for a fresh index, or go on knowingly with %s.';
  rsExpiredRefreshOrAllow = 'Refresh for a fresh index, or allow the site''s expired index in Sites.';
  rsNothingToDo = 'Nothing to do: every package of the plan stays as it is.';
  rsUseUnpacked = 'Use %s, which is unpacked in %s';
  rsDownloadCheckUnpack = 'Download %s (%d bytes), check its SHA-256 %s, unpack it into %s';
  rsWhenSiteCopyFails = 'When the site''s copy cannot be had: %s';
  rsPackageFileMissingFromArchive = 'Package file missing from archive: %s';
  rsWriteCompilerConfig = 'Write %s from selected package search paths';
  rsRetainFolder = 'Retain %s: a Lazarus build still links to these files.';
  rsDeleteUnusedFolder = 'Delete unused package folder %s';
  rsSaveRemainingUsers = 'Save remaining package users in %s';
  rsKeptInIDERunRemove = 'Kept: %s is installed in the IDE of that Lazarus. In Lazarus, choose Package, Install/Uninstall Packages..., ' +
    'select %s in the list "Install", press "Uninstall selection", then "Rebuild IDE". After that, remove its link under Package, ' + 'Package Links..., then run %s again.';
  rsKeptInIDEPressRemove = 'Kept: %s is installed in the IDE of that Lazarus. In Lazarus, choose Package, Install/Uninstall Packages..., ' +
    'select %s in the list "Install", press "Uninstall selection", then "Rebuild IDE". After that, remove its link under Package, ' +
    'Package Links..., then press Remove again.';
  rsKeptLinkedRunRemove = 'Kept: that Lazarus still links %s. In Lazarus, choose Package, Package Links..., tick %s, press "Delete selected", ' + 'then run %s again.';
  rsKeptLinkedPressRemove = 'Kept: that Lazarus still links %s. In Lazarus, choose Package, Package Links..., tick %s, press "Delete selected", ' + 'then press Remove again.';
  rsNoMatchingInstallation = 'No matching managed installation: %s';
  rsRegenerateFromRemaining = 'Regenerate %s from remaining compiler selections';
  rsHeldStaysAt = '%s is held and stays at %s.';
  rsReleaseItWith = 'Release it with: %s';
  rsNoNewerReleases = 'No newer releases found.';
  rsRegenerateAfterRetiring = 'Regenerate %s after retiring old uses';
  rsWithdrawnAdvice = 'Run "%s" after a refresh for a newer release, pick another with "%s", or remove it with "%s".';
  rsRemovedAdvice = 'What is installed keeps working and gets no updates. Remove it with "%s" if you no longer want it.';
  rsWarningInstalledWithdrawn = 'Warning: %s %s is installed and was withdrawn by its site: %s';
  rsWarningInstalledNotOffered = 'Warning: %s is installed and is no longer offered by its site.';
  rsNameARelease = 'Name a release by its tag or the start of its commit';
  rsNoReleaseWithRef = 'No release of %s has the tag or commit %s.';
  rsSeeCommand = 'See: %s';
  rsSeveralReleasesFit = 'More than one release of %s fits %s. Give more of the commit.';
  rsNoPackageNamedFor = 'No package is named for %s';
  rsNoteNoLongerReviewed = 'Note: %s is recorded as reviewed, and its site does not list it as reviewed now [%s]';
  rsNoCatalogChecked = 'No catalog has checked this package: %s';
  rsNobodyReviewedIt = 'Nobody reviewed it and no site vouches for its archive. Its SHA-256 is recorded when it is fetched.';
  rsFetchUnlistedPlan = 'Fetch it, unpack it under %s with every archive check, read its package files, then link them.';
  rsUnlistedNotAllowed = 'A package from outside the catalogs was not allowed, so nothing was fetched. Allow it with %s.';
  rsSourceHoldsNoPackage = 'The source holds no package file that can be used.';
  rsSourceHoldsNoPackageNamed = 'The source holds no package named %s. It holds: %s';
  rsSourceHoldsSeveral = 'The source holds several package files: %s. Name the ones to install with %s.';
  rsNoteRequiresMissing = 'Note: %s requires %s, which this installation does not have. Install it first.';
  rsInvalidHoldsFile = 'Invalid holds file: %s';
  rsSeveralInstalledNamed = 'More than one installed entry is named %s. Use %s.';
  rsIsHeld = '%s is held: %s and %s leave it where it is.';
  rsNoLongerHeld = '%s is no longer held.';
  rsKeepForRollback = 'Keep %s for a rollback.';
  rsNoEarlierReleaseKept = 'No earlier release of %s is kept for this installation. An update keeps one until it is cleaned up.';
  rsRollBack = 'Roll %s back to %s %s in %s';
  rsPackageFileMissingFromKept = 'Package file missing from the kept release: %s';
  rsRegenerate = 'Regenerate %s';
  rsLazarusKeepsNewerLink = 'Lazarus keeps its link to the newer release too. When it still opens that one, remove the link in Lazarus Package Links.';
  rsRunHoldToKeep = 'Run "%s" to keep %s from moving it forward again.';
  rsHoldToKeepUpdateAll = 'Hold it to keep Update all from moving it forward again.';
  rsNameAUnit = 'Name a unit';
  rsCouldNotAskSite = 'Could not ask %s: %s';
  rsNoSiteCouldBeAsked = 'No site could be asked. %s: %s';
  rsCountedInstall = 'Counted this install of %s at %s.';
  rsInstallNotCountedUnconfirmed = 'The install was not counted: the site did not confirm it.';
  rsInstallNotCounted = 'The install was not counted: %s';

  // ppb, the command line
  rsHelpUsage = 'Usage: %s <command> [options]';
  // The command list of --help.  The commands and options stay in English; %s is the portfolio file name.
  rsHelpCommands =
    '  site add <url> [--all] [--key <base64>] [--allow-unsigned] [--allow-expired] | site list | site remove <url>'#10 +
    '  site token <url> <token>   (a token of - is read from standard input)'#10 + '  refresh | search <words> | show <name>'#10 +
    '  search [<words>] --works | --untested | --fails [--build <name> | --fpc]'#10 + '  search [<words>] --category <name>'#10 +
    '  search [<words>] --kind <package|library|application|other|unknown> | --all-kinds'#10 + '  builds | builds add --lazarus <dir> [--config <dir>] [--name <text>]'#10 +
    '  builds add --fpcupdeluxe <ini file> [--name <text>]'#10 + '  builds remove <name>'#10 + '  list [--build <name> | --fpc]'#10 +
    '  install <name> [--build <name> | --fpc] [--compile] [--install-ide]'#10 +
    '          [--allow-commands] [--allow-unreviewed] [--allow-expired] [--widgetset <name>] [--report]'#10 +
    '          [--replace-links] [--provider <package>=<key>]...'#10 + '  install <name>@<tag or start of commit> [the options of install]'#10 +
    '  install --from <zip address | zip file | folder> [--name <text>] [--package <name>]...'#10 + '          [--allow-unlisted] [--build <name> | --fpc] [--compile]'#10 +
    '  versions <name> | which <unit> | audit'#10 + '  outdated | update [<name>] | remove <name> [--build <name> | --fpc]'#10 +
    '  hold <name> | unhold <name> | rollback <name> [--build <name> | --fpc]'#10 +
    '  portfolio init | portfolio add <name>[@<tag or commit>] | portfolio check [--build <name> | --fpc]'#10 +
    '  portfolio install [--build <name> | --fpc] [--compile] [--allow-withdrawn] [--allow-expired]'#10 +
    '  portfolio save [--build <name> | --fpc]   (all: [--file <path>], %s here when left out. save --file - prints it)'#10 +
    '  clean [--all-versions] | doctor | config [count-installs on|off|ask]'#10 +
    '  providers [--build <name> | --fpc] | providers forget <package> [--build <name> | --fpc]'#10 + '  report';
  rsHelpOptions =
    'Options: --lazarus <dir> --config <dir> --packages-root <dir>'#10 + '         --json (reading commands and install --dry-run), --dry-run, --yes, --help, --version'#10 +
    'An ambiguous package can be named as site|key. Quote the value in a shell.';
  rsMissingValue = 'Missing value for %s';
  rsEmptyValue = 'Empty value for %s';
  rsUseOneTestedFilter = 'Use one of --works, --untested and --fails';
  rsProviderTakes = '--provider takes <package>=<key>';
  rsUnknownOption = 'Unknown option: %s';
  rsCommandRequired = 'A command is required. Use --help.';
  rsUnknownCommand = 'Unknown command: %s';
  rsFpcNotWithBuild = '--fpc cannot be combined with Lazarus build options';
  rsUseBuildOrLazarus = 'Use --build or --lazarus';
  rsConfigNeedsLazarus = '--config requires --lazarus';
  rsCompileApplies = '--compile and --install-ide apply to install, update and portfolio install';
  rsReplaceLinksApplies = '--replace-links and --provider apply to install, update and portfolio install';
  rsAllowCommandsApplies = '--allow-commands, --allow-unreviewed, --widgetset and --report apply to install, update and portfolio install';
  rsAllowWithdrawnApplies = '--allow-withdrawn applies to portfolio install';
  rsFromApplies = '--from, --package and --allow-unlisted apply to install';
  rsPackageNeedsFrom = '--package and --allow-unlisted need --from';
  rsAllVersionsApplies = '--all-versions applies to clean';
  rsFileApplies = '--file applies to portfolio';
  rsTestedFilterApplies = '--works, --untested and --fails apply to search';
  rsCategoryApplies = '--category applies to search';
  rsKindApplies = '--kind and --all-kinds apply to search';
  rsUseKindOrAllKinds = 'Use --kind or --all-kinds';
  rsKindTakes = '--kind takes package, library, application, other or unknown';
  rsAllApplies = '--all applies to site add';
  rsKeyApplies = '--key applies to site add';
  rsAllowUnsignedApplies = '--allow-unsigned applies to site add';
  rsAllowExpiredApplies = '--allow-expired applies to install, update, portfolio install and site add';
  rsUsedWithoutKey = 'Its index is used without a signature check, as --allow-unsigned allows.';
  rsSiteAllowsExpired = 'Installs from its index go on after the index expires, as --allow-expired allows.';
  rsKeyTakes = '--key takes the base64 text of the site''s 32-byte public key';
  rsNameApplies = '--name applies to builds add and to install --from';
  rsFpcupdeluxeApplies = '--fpcupdeluxe applies to builds add';
  rsUseLazarusOrFpcupdeluxe = 'Use --lazarus or --fpcupdeluxe';
  rsJSONApplies = '--json applies to reading commands and to install with --dry-run';
  rsWrongArgumentCount = 'Wrong number of arguments. Use --help.';
  rsChooseOneBuild = 'Choose one Lazarus build with --build or --lazarus, or use --fpc. Run builds to list choices.';
  // The build's name, its folder and where it was found.
  rsUsingBuild = 'Using %s in %s (found: %s). Name another with --build or --lazarus.';
  rsAskRebuildIDE = 'Rebuild the selected Lazarus IDE with design-time packages? [y/N] ';
  rsIDERebuildCanceled = 'IDE rebuild canceled.';
  rsAskOneBuildCommand = 'Let lazbuild run the 1 build command listed above? [y/N] ';
  rsAskBuildCommands = 'Let lazbuild run the %d build commands listed above? [y/N] ';
  rsAskOneSource = 'Fetch the 1 entry listed above that is not reviewed or comes from another site? [y/N] ';
  rsAskSources = 'Fetch the %d entries listed above that are not reviewed or come from another site? [y/N] ';
  rsAskReplace = 'Use the catalog''s copy of %s instead? [y/N] ';
  // The project, its key, the reason ("because it ..."), and the command that lists the others.
  rsTakingOneOther = 'Taking %s from %s because %s; 1 other project has that name: %s lists them';
  rsTakingOthers = 'Taking %s from %s because %s; %d other projects have that name: %s lists them';
  rsAndMoreCount = 'and %d more';
  // Columns of a candidate in the list of entries that answer to a name.
  rsCandidateStars = '%d stars';
  rsCandidateReviewed = 'reviewed';
  rsCandidateNotReviewed = 'not reviewed';
  rsCandidateWorksWith = 'works with %s';
  rsCandidateFailsWith = 'fails with %s';
  rsCandidateNotTestedWith = 'not tested with %s';
  rsInstallTakesFirst = 'An install of %s takes the first, because %s.';
  rsNameByKey = 'Name the one you mean by its key: %s';
  rsSameKeyTwoSites = 'Two sites use the same key here: put the site in front, "%s".';
  rsAskUnlisted = 'Fetch and install it anyway? [y/N] ';
  rsAskWhichPackages = 'Install which package files? Numbers with spaces between them, or all: ';
  rsAskCount = 'Count this install for the package''s popularity? Nothing about you is sent or kept. [y/N] ';
  rsCountedNow = 'Installs are counted from now on. Change that with: %s';
  rsNotCounted = 'Installs are not counted. Change that with: %s';
  rsNameRefAfterAt = 'Name a tag or the start of a commit after the @';
  rsFileDashApplies = '--file - applies to portfolio save';
  rsDryWrite = 'Write %s';
  rsWrotePortfolio = 'Wrote %s. Record packages with: %s';
  rsDryRecord = 'Record %s in %s';
  rsInStep = 'In step with %s.';
  // How many entries, of how many, and the command that sets it right.
  rsNotInStep = '%d of %d not in step. Run: %s';
  rsWrotePortfolioSave = 'Wrote %s. Install it elsewhere with: %s';
  rsLeftOutOfPortfolio = 'Left out, it comes from no catalog or its package file is not recorded: %s';
  rsUnknownPortfolioCommand = 'Unknown portfolio command';
  rsAuditClean = 'Nothing installed is withdrawn or removed, by the saved indexes. Run refresh for the newest ones.';
  // Columns of a release in the list of versions.
  rsVersionNotInstallable = 'not installable from the catalog';
  rsVersionInstallable = 'installable';
  rsVersionLatest = 'latest';
  rsVersionOnDisk = 'on disk';
  rsVersionWithdrawn = 'WITHDRAWN: %s';
  rsNoRelease = 'The site lists no release of %s.';
  rsInstallOneWith = 'Install one with: %s@<tag or start of commit>';
  // The unit, its package and the project.
  rsUnitInPackage = '%s  in package %s of %s';
  rsUnitInPackageUnreviewed = '%s  in package %s of %s (not reviewed)';
  rsNoUnitNamed = 'No package of the configured sites has a unit named %s.';
  rsNoProblem = 'No problem found.';
  rsOneProblem = '1 problem found.';
  rsProblems = '%d problems found.';
  rsSettingIs = 'The setting is %s';
  // The setting and its value, then the settings file.
  rsDrySaveSetting = 'Save %s in %s';
  rsUnknownProvidersCommand = 'Unknown providers command';
  rsNameThePackage = 'Name the package: %s';
  rsNoProjectChosenFor = 'No project was chosen for %s in this installation.';
  rsDryForgetProvider = 'Forget the project chosen for %s in %s';
  rsForgotProvider = 'Forgot %s for %s. The next install asks again.';
  rsNoProviderSaved = 'No project was chosen for a required package in this installation.';
  rsReportCanBeSent = 'A report of this result can be sent to the catalog site with: %s';
  rsReportNotSent = 'The report was not sent: %s';
  rsSiteAllEntries = '(all entries)';
  rsSiteTokenStored = '(token stored)';
  rsSiteKey = 'key %s';
  rsSiteUnsignedAllowed = '(allowed without a key)';
  rsSiteExpiredAllowed = '(expired index allowed)';
  rsSiteNoKey = '(no signing key kept)';
  rsTokenEmpty = 'The token is empty';
  rsTokenHasSpace = 'The token holds a space or control character';
  rsTokenHttpsOnly = 'A token is stored only for an https site. %s is not one.';
  rsDrySaveToken = 'Save the API token for %s in %s';
  rsTokenStored = 'The API token for %s is stored in %s';
  rsUnknownSiteCommand = 'Unknown site command';
  rsDrySaveSites = 'Save site list: %s';
  rsKeyAskedAgain = 'The key is asked for again at the next refresh. Until the site serves one, its index is not used.';
  rsSigningKeyOf = 'Signing key of %s: %s';
  rsDrySaveIniBuild = 'Save the build named by %s in %s';
  rsAddedBuild = 'Added %s';
  rsBuildsAddNeeds = 'builds add needs --lazarus <dir> or --fpcupdeluxe <ini file>';
  rsDrySaveBuild = 'Save build %s in %s';
  rsDryRemoveBuild = 'Remove build %s from %s';
  rsNoBuildByHand = 'No build added by hand has the name %s';
  rsUnknownBuildsCommand = 'Unknown builds command';
  // Lines of the list of builds.
  rsBuildConfig = 'config: %s';
  rsBuildCompiler = 'compiler: %s';
  rsNoneFound = 'none found';
  rsBuildFound = 'found: %s';
  rsNoBuildAddOne = 'No Lazarus build was found. Add one with: %s';
  // Lines of show.
  rsShowKindApplication = 'Kind: application. Its package files are mostly copies of other projects''.';
  rsShowKind = 'Kind: %s';
  rsShowRelease = 'Release: %s %s';
  rsShowLicense = 'License: %s';
  rsShowCategories = 'Categories: %s';
  rsShowCopyHome = '(a copy: its home is %s)';
  rsShowCopy = '(a copy)';
  rsShowRequires = 'requires %s %s';
  rsNoResultsWaiting = 'No results are waiting to be sent.';
  rsOneResultNotSent = '1 result was not sent and is kept for later.';
  rsResultsNotSent = '%d results were not sent and are kept for later.';
  // Marks after an installed package in list.
  rsTagManaged = '[managed]';
  rsTagIDE = '[IDE]';
  rsTagUnlisted = '[from no catalog]';
  rsTagHeld = '[held]';
  rsTagWithdrawn = '[WITHDRAWN]';
  rsTagRemoved = '[no longer offered]';
  rsJSONNotInstallFrom = '--json does not apply to install --from';
  rsNoCategory = 'No entry of the catalog has the category "%s".';
  rsItsCategories = 'Its categories: %s.';
  rsLooseReports = 'Some entries have no report for exactly these versions. Reports with the same major and minor versions were used for them.';
  rsOutdatedHeld = '(held)';
  rsUpdateUsesRecorded = 'update uses the recorded builds for each package';


implementation

end.
