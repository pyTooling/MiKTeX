#!/bin/bash
# Wrapper of the Mermaid CLI (mmdc) for containers: Chrome can't use its sandbox there, so the Puppeteer configuration
# '/usr/local/share/puppeteer/config.json' (option '--no-sandbox') is passed, unless the caller passes an own one.
# The browser is in the shared directory (see 'Dockerfile.Specific'); also when the environment was reset, e.g. by sudo.
export PUPPETEER_CACHE_DIR="${PUPPETEER_CACHE_DIR:-/usr/local/share/puppeteer}"

for arg in "$@"; do
	case "$arg" in
		-p|--puppeteerConfigFile|--puppeteerConfigFile=*) exec /usr/bin/mmdc "$@" ;;
	esac
done
exec /usr/bin/mmdc --puppeteerConfigFile /usr/local/share/puppeteer/config.json "$@"
