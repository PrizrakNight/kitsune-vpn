/// Quotes [value] for safe use as a single POSIX shell word.
String shellQuote(String value) => "'${value.replaceAll("'", r"'\''")}'";
