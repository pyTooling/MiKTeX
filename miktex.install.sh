#! /bin/bash
# The MIT License (MIT)
#
# Copyright © 2026 The pyTooling Authors
#
# Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
# documentation files (the “Software”), to deal in the Software without restriction, including without limitation the
# rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit
# persons to whom the Software is furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all copies or substantial portions of the
# Software.
#
# THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE
# WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
# COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
# OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
#
# miktex.install.sh <file>
#
# Install the MiKTeX packages listed in the file for all users, one package ID per line. If a CTAN mirror fails, the next
# one in '/etc/ctan.mirrors' is used for the packages still missing.

mirrorFile="/etc/ctan.mirrors"
logFile="/var/log/miktex/mpmcli_admin.log"

packageFile="$1"
if [[ $# -ne 1 || ! -f "${packageFile}" ]]; then
	printf -- "Usage: miktex.install.sh <file with package IDs>\n" 1>&2
	exit 1
elif [[ ! -f "${mirrorFile}" ]]; then
	printf -- "File '%s' with the CTAN mirrors doesn't exist.\n" "${mirrorFile}" 1>&2
	exit 1
fi

missingFile="$(mktemp)" || exit 1
trap 'rm -f "${missingFile}"' EXIT

# The list is read before, as 'miktex' could read from STDIN.
mapfile -t mirrors < "${mirrorFile}"
for mirror in "${mirrors[@]}"; do
	repository="${mirror}/systems/win32/miktex/tm/packages/"

	printf -- "Installing packages from '%s' ...\n" "${repository}"
	if miktex --admin --verbose packages update-package-database --repository="${repository}"; then
		# MiKTeX refuses to install an installed package, e.g. if another mirror failed after some of the packages.
		grep -vxFf <(miktex --admin packages list --template '{isInstalled} {id}\n' | sed -n 's/^true //p') \
			"${packageFile}" > "${missingFile}"
		if [[ ! -s "${missingFile}" ]]; then
			exit 0
		elif miktex --admin --verbose packages install --repository="${repository}" --package-id-file="${missingFile}"; then
			exit 0
		fi
	fi

	printf -- "Packages couldn't be installed from '%s'.\n" "${repository}" 1>&2
done

printf -- "Packages couldn't be installed from any CTAN mirror.\n" 1>&2
[[ -f "${logFile}" ]] && cat "${logFile}"
exit 1
