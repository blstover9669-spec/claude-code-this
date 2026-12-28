#!/bin/bash
# Build framework/out/core.dex from our Java classes.  Needs: javac, D8 (R8JAR) and the Android 6 class files (BASE).
set -e; cd "$(dirname "$0")"; BASE=${BASE:?class files jar}; R8JAR=${R8JAR:?r8.jar}; O=${1:-out}; mkdir -p $O; python3 patch.py $O/java; rm -rf $O/cls; mkdir -p $O/cls
unset JAVA_TOOL_OPTIONS _JAVA_OPTIONS
find $O/java -name '*.java' > $O/files; javac -nowarn -g:lines,source -source 8 -target 8 -XDignore.symbol.file -proc:none -implicit:none -encoding UTF-8 -bootclasspath $BASE -d $O/cls @$O/files 2>&1 | grep -v -E '^(Note|warning|[0-9]+ warn)' | head -${ERR:-40} || true
(cd $O/cls && jar cf ../core.jar .); java -Xmx1500m -cp $R8JAR com.android.tools.r8.D8 --release --min-api 23 --android-platform-build --lib $BASE --output $O/coredex.zip $O/core.jar 2>&1 | grep -v -i -E 'warning|^$|Type .* was not found|Missing class' | head -10 || true
unzip -o -q -p $O/coredex.zip classes.dex > $O/core.dex; ls -la $O/core.dex | awk '{print "core.dex", $5}'
