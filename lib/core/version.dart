/// This copy of Sable's version (set when it's built with
/// --dart-define=SABLE_VERSION; "dev" otherwise, which never updates itself).
const appVersion = String.fromEnvironment('SABLE_VERSION', defaultValue: 'dev');
