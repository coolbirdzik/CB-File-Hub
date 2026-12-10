#!/usr/bin/env bash

# Shared by the build and the CI signing preflight.
# Without MACOS_TEAM_ID, use the legacy self-signed identity.
MACOS_TEAM_ID="${MACOS_TEAM_ID:-}"
MACOS_SIGN_IDENTITY="${MACOS_SIGN_IDENTITY:-CB File Hub Signing}"

# Prints the Team ID (certificate subject OU) of the certificate with SHA-1 $1.
macos_cert_team_id() {
    security find-certificate -a -Z -p ${MACOS_SIGNING_KEYCHAIN:+"$MACOS_SIGNING_KEYCHAIN"} 2>/dev/null |
        awk -v hash="$1" '/^SHA-256 hash:/ { keep = 0; next } /^SHA-1 hash:/ { keep = ($3 == hash); next } keep' |
        openssl x509 -noout -subject -nameopt multiline 2>/dev/null |
        awk -F' = ' '/organizationalUnitName/ { print $2; exit }'
}

# Prints the SHA-1 of the signing certificate, or "-" (ad-hoc) when it is not
# in the keychain. Signing by hash avoids ambiguity with duplicate names.
# MACOS_REQUIRE_SIGN_IDENTITY=1 makes a missing certificate an error.
# MACOS_SIGNING_KEYCHAIN limits lookup to a specific keychain.
resolve_macos_sign_identity() {
    local hash="" line candidate name
    while IFS= read -r line; do
        # Revoked or expired certificates are listed too; they cannot sign.
        case "$line" in *CSSMERR_TP_CERT_REVOKED* | *CSSMERR_TP_CERT_EXPIRED*) continue ;; esac
        candidate=$(awk '{ print $2 }' <<<"$line")
        name=$(sed -E 's/^[^"]*"([^"]*)".*/\1/' <<<"$line")
        if [ -n "$MACOS_TEAM_ID" ]; then
            case "$name" in "Apple Development:"* | "Developer ID Application:"*) ;; *) continue ;; esac
            [ "$(macos_cert_team_id "$candidate")" = "$MACOS_TEAM_ID" ] || continue
        elif [ "$name" != "$MACOS_SIGN_IDENTITY" ]; then
            continue
        fi
        hash=$candidate
        break
    done < <(security find-identity -p codesigning ${MACOS_SIGNING_KEYCHAIN:+"$MACOS_SIGNING_KEYCHAIN"} 2>/dev/null |
        grep -E '^ *[0-9]+\) [0-9A-F]{40} "')
    if [ -n "$hash" ]; then
        echo "$hash"
    elif [ "${MACOS_REQUIRE_SIGN_IDENTITY:-}" = "1" ]; then
        return 1
    else
        echo "-"
    fi
}

macos_sign_identity_label() {
    if [ -n "$MACOS_TEAM_ID" ]; then
        echo "Apple Development certificate of team $MACOS_TEAM_ID"
    else
        echo "\"$MACOS_SIGN_IDENTITY\""
    fi
}
