#!/bin/sh
set -eu

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
MONOREPO_DIR="$(CDPATH='' cd -- "${SCRIPT_DIR}/.." && pwd)"
cd "${SCRIPT_DIR}"

if [ -n "${CONTAINER_RT:-}" ]; then
	RT="${CONTAINER_RT}"
elif command -v podman >/dev/null 2>&1; then
	RT="podman"
elif command -v docker >/dev/null 2>&1; then
	RT="docker"
else
	echo "ERROR: Neither podman nor docker was found in PATH." >&2
	exit 1
fi

if [ -z "${RCN_OS_VERSION:-}" ]; then
	if command -v git >/dev/null 2>&1 && git -C "${SCRIPT_DIR}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
		RCN_OS_VERSION="$(git -C "${SCRIPT_DIR}" describe --tags --always --dirty 2>/dev/null || true)"
	fi
fi
if [ -z "${RCN_OS_VERSION:-}" ]; then
	RCN_OS_VERSION="dev"
fi
if [ "$(printf '%s\n' "${RCN_OS_VERSION}" | wc -l)" -ne 1 ] || \
	! printf '%s\n' "${RCN_OS_VERSION}" | LC_ALL=C grep -Eq '^[A-Za-z0-9._+-]{1,128}$'; then
	echo "ERROR: Invalid RCN_OS_VERSION '${RCN_OS_VERSION}': must be 1-128 characters matching [A-Za-z0-9._+-] on a single line." >&2
	exit 1
fi

if [ "${SKIP_ENDPOINT_BUILD:-0}" != "1" ] && [ -f "${MONOREPO_DIR}/endpoint/BUILD.bazel" ]; then
	BAZEL_CMD=""
	if command -v bazelisk >/dev/null 2>&1; then
		BAZEL_CMD="bazelisk"
	elif command -v bazel >/dev/null 2>&1; then
		BAZEL_CMD="bazel"
	fi

	if [ -n "${BAZEL_CMD}" ]; then
		echo "Cross-compiling //endpoint:endpoint (${RCN_OS_VERSION}) for linux/arm64 via ${BAZEL_CMD}..."
		(
			cd "${MONOREPO_DIR}"
			RCN_VERSION="${RCN_OS_VERSION}" "${BAZEL_CMD}" build \
				--stamp \
				--workspace_status_command="${MONOREPO_DIR}/tools/workspace_status.sh" \
				--platforms=@rules_go//go/toolchain:linux_arm64 \
				--@rules_go//go/config:pure \
				//endpoint:endpoint
		)
		ENDPOINT_BIN="${MONOREPO_DIR}/bazel-bin/endpoint/endpoint_/endpoint"
		if [ ! -f "${ENDPOINT_BIN}" ]; then
			ENDPOINT_REL="$(
				cd "${MONOREPO_DIR}"
				RCN_VERSION="${RCN_OS_VERSION}" "${BAZEL_CMD}" cquery \
					--output=files \
					--stamp \
					--workspace_status_command="${MONOREPO_DIR}/tools/workspace_status.sh" \
					--platforms=@rules_go//go/toolchain:linux_arm64 \
					--@rules_go//go/config:pure \
					//endpoint:endpoint 2>/dev/null | head -n 1
			)"
			ENDPOINT_BIN="${MONOREPO_DIR}/${ENDPOINT_REL}"
		fi
		if [ ! -f "${ENDPOINT_BIN}" ]; then
			echo "ERROR: Built endpoint binary not found at ${ENDPOINT_BIN}" >&2
			exit 1
		fi
		install -m 0755 "${ENDPOINT_BIN}" "${SCRIPT_DIR}/endpoint"
	elif [ ! -f "${SCRIPT_DIR}/endpoint" ]; then
		echo "WARNING: bazelisk/bazel not found; expecting pre-staged ${SCRIPT_DIR}/endpoint." >&2
	fi
fi

if [ -f "${SCRIPT_DIR}/endpoint" ]; then
	if command -v file >/dev/null 2>&1; then
		FILE_INFO="$(file "${SCRIPT_DIR}/endpoint")"
		echo "Staged endpoint binary: ${FILE_INFO}"
		case "${FILE_INFO}" in
			*ELF*"ARM aarch64"*"statically linked"*) ;;
			*)
				echo "ERROR: ${SCRIPT_DIR}/endpoint is not a statically linked ELF ARM aarch64 binary: ${FILE_INFO}" >&2
				exit 1
				;;
		esac
	fi
elif [ "${ALLOW_MISSING_ENDPOINT:-0}" != "1" ]; then
	echo "ERROR: ${SCRIPT_DIR}/endpoint is missing." >&2
	echo "       Run inside the monorepo with bazelisk installed, pre-stage an aarch64 binary at ${SCRIPT_DIR}/endpoint," >&2
	echo "       or set ALLOW_MISSING_ENDPOINT=1 to override." >&2
	exit 1
fi

echo "Building RCN OS ${RCN_OS_VERSION} image using ${RT} (${BUILDER_IMAGE:-ghcr.io/raspi-alpine/builder})..."
exec "${RT}" run \
	--rm \
	--env-file "${SCRIPT_DIR}/rcn_os.env" \
	-e "ALLOW_MISSING_ENDPOINT=${ALLOW_MISSING_ENDPOINT:-0}" \
	-e "RCN_OS_VERSION=${RCN_OS_VERSION}" \
	-v "${SCRIPT_DIR}:/input" \
	-v "${SCRIPT_DIR}:/output" \
	"${BUILDER_IMAGE:-ghcr.io/raspi-alpine/builder}"
