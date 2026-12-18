#!/usr/bin/env bash
set -euo pipefail

TITLE="${1:-}"
BODY="${2:-}"
LOG_FILE="/home/arm/logs/arr_import.log"

# --- CONFIGURATION ---
LOCAL_ARM_RAW="/home/arm/media/raw"
LOCAL_ARM_COMPLETED="/home/arm/media/completed"

RADARR_URL="http://radarr:7878"
# RADARR_API_KEY="YOUR_RADARR_API_KEY"
RADARR_ROOT_FOLDER="/mnt/prb-fs-1/Media/movies"
RADARR_QUALITY_PROFILE=1                  # Usually 1 = Any (verify via /api/v3/qualityprofile)

SONARR_URL="http://sonarr:8989"
# SONARR_API_KEY="YOUR_SONARR_API_KEY"
SONARR_ROOT_FOLDER="/mnt/prb-fs-1/Media/television"
SONARR_QUALITY_PROFILE=1                  # Usually 1 = Any (verify via /api/v3/qualityprofile)
# ---------------------

log() {
    echo "[$(date)] $1" >> "$LOG_FILE"
}

log "Triggered | Title: '$TITLE' | Body: '$BODY'"

# 1. Trigger on rip completion
if [[ "${BODY,,}" != *"rip complete"* ]]; then
    log "Skipping non-rip-complete event."
    exit 0
fi

# 2. Extract the media name from $BODY and strip any file extension (e.g., .mp4, .mkv)
MEDIA_NAME=$(echo "$BODY" | sed -E 's/[[:space:]]*rip complete.*//I' | xargs)

if [[ -z "$MEDIA_NAME" || "$MEDIA_NAME" == "ARM notification" ]]; then
    MEDIA_NAME=$(echo "$TITLE" | xargs)
fi

# Remove video extension if ARM passed one in the notification
MEDIA_NAME="${MEDIA_NAME%.*}"

# Replace hyphens with spaces for Radarr, and strip year for Sonarr
RADARR_SEARCH_TERM=$(echo "$MEDIA_NAME" | tr '-' ' ' | xargs)
SONARR_SEARCH_TERM=$(echo "$RADARR_SEARCH_TERM" | sed -E 's/\s*\([0-9]{4}\)\s*$//')

log "Parsed Media Name: '$MEDIA_NAME' (Radarr term: '$RADARR_SEARCH_TERM' | Sonarr term: '$SONARR_SEARCH_TERM')"

if ! command -v jq >/dev/null 2>&1; then
    log "ERROR: 'jq' is not installed in the ARM container. Cannot parse lookup responses."
    exit 1
fi

# Helper: returns 0 if an exact folder, year-suffixed folder ("Name (...)"), or matching media file exists
media_exists_in() {
    local base_dir="$1"
    local name="$2"
    [[ -d "$base_dir/$name" ]] \
        || compgen -G "$base_dir/$name (*)" >/dev/null 2>&1 \
        || compgen -G "$base_dir/$name.*" >/dev/null 2>&1
}


add_movie_to_radarr() {
    log "Checking Radarr library for '$RADARR_SEARCH_TERM'..."

    if [[ -z "${RADARR_API_KEY:-}" || "$RADARR_API_KEY" == "YOUR_RADARR_API_KEY" ]]; then
        log "ERROR: RADARR_API_KEY is unset or still set to placeholder."
        return 1
    fi

    local http_code
    LOOKUP_JSON=$(curl -sS -w "\n%{http_code}" -G "$RADARR_URL/api/v3/movie/lookup" \
        -H "Host: localhost:7878" \
        -H "X-Api-Key: $RADARR_API_KEY" \
        --data-urlencode "term=$RADARR_SEARCH_TERM" 2>>"$LOG_FILE") || {
        log "ERROR: curl failed connecting to Radarr ($RADARR_URL)."
        return 1
    }

    http_code=$(echo "$LOOKUP_JSON" | tail -n1)
    LOOKUP_JSON=$(echo "$LOOKUP_JSON" | sed '$d')

    if [[ "$http_code" != "200" ]]; then
        log "ERROR: Radarr lookup returned HTTP $http_code. Response: $LOOKUP_JSON"
        return 1
    fi

    FIRST_MATCH=$(echo "$LOOKUP_JSON" | jq '.[0] // empty' 2>>"$LOG_FILE") || {
        log "ERROR: Failed to parse Radarr JSON response: $LOOKUP_JSON"
        return 1
    }

    if [[ -z "$FIRST_MATCH" ]]; then
        log "WARNING: No Radarr match found for '$RADARR_SEARCH_TERM'."
        return 1
    fi

    TMDB_ID=$(echo "$FIRST_MATCH" | jq '.tmdbId')
    EXISTING=$(curl -sS "$RADARR_URL/api/v3/movie?tmdbId=$TMDB_ID" \
        -H "Host: localhost:7878" \
        -H "X-Api-Key: $RADARR_API_KEY" | jq 'length')

    if [[ "$EXISTING" -eq 0 ]]; then
        log "Adding movie (TMDB: $TMDB_ID) to Radarr..."
        ADD_PAYLOAD=$(echo "$FIRST_MATCH" | jq \
            --arg root "$RADARR_ROOT_FOLDER" \
            --argjson qp "$RADARR_QUALITY_PROFILE" \
            '. + {
                rootFolderPath: $root,
                qualityProfileId: $qp,
                monitored: true,
                addOptions: { searchForMovie: false }
            }')

        ADD_RES=$(curl -sS -X POST "$RADARR_URL/api/v3/movie" \
            -H "Host: localhost:7878" \
            -H "X-Api-Key: $RADARR_API_KEY" \
            -H "Content-Type: application/json" \
            -d "$ADD_PAYLOAD")
        log "Radarr Add Response: $ADD_RES"
    else
        log "Movie (TMDB: $TMDB_ID) already exists in Radarr."
    fi
}


add_series_to_sonarr() {
    log "Checking Sonarr library for '$SONARR_SEARCH_TERM'..."

    if [[ -z "${SONARR_API_KEY:-}" || "$SONARR_API_KEY" == "YOUR_SONARR_API_KEY" ]]; then
        log "ERROR: SONARR_API_KEY is unset or still set to placeholder."
        return 1
    fi

    local http_code
    LOOKUP_JSON=$(curl -sS -w "\n%{http_code}" -G "$SONARR_URL/api/v3/series/lookup" \
        -H "Host: localhost:8989" \
        -H "X-Api-Key: $SONARR_API_KEY" \
        --data-urlencode "term=$SONARR_SEARCH_TERM" 2>>"$LOG_FILE") || {
        log "ERROR: curl failed connecting to Sonarr ($SONARR_URL)."
        return 1
    }

    http_code=$(echo "$LOOKUP_JSON" | tail -n1)
    LOOKUP_JSON=$(echo "$LOOKUP_JSON" | sed '$d')

    if [[ "$http_code" != "200" ]]; then
        log "ERROR: Sonarr lookup returned HTTP $http_code. Response: $LOOKUP_JSON"
        return 1
    fi

    FIRST_MATCH=$(echo "$LOOKUP_JSON" | jq '.[0] // empty' 2>>"$LOG_FILE") || {
        log "ERROR: Failed to parse Sonarr JSON response: $LOOKUP_JSON"
        return 1
    }

    if [[ -z "$FIRST_MATCH" ]]; then
        log "WARNING: No Sonarr match found for '$SONARR_SEARCH_TERM'."
        return 1
    fi

    TVDB_ID=$(echo "$FIRST_MATCH" | jq '.tvdbId')
    EXISTING=$(curl -sS "$SONARR_URL/api/v3/series?tvdbId=$TVDB_ID" \
        -H "Host: localhost:8989" \
        -H "X-Api-Key: $SONARR_API_KEY" | jq 'length')

    if [[ "$EXISTING" -eq 0 ]]; then
        log "Adding series (TVDB: $TVDB_ID) to Sonarr..."
        ADD_PAYLOAD=$(echo "$FIRST_MATCH" | jq \
            --arg root "$SONARR_ROOT_FOLDER" \
            --argjson qp "$SONARR_QUALITY_PROFILE" \
            '. + {
                rootFolderPath: $root,
                qualityProfileId: $qp,
                monitored: true,
                seasonFolder: true,
                addOptions: { searchForMissingEpisodes: false }
            }')

        ADD_RES=$(curl -sS -X POST "$SONARR_URL/api/v3/series" \
            -H "Host: localhost:8989" \
            -H "X-Api-Key: $SONARR_API_KEY" \
            -H "Content-Type: application/json" \
            -d "$ADD_PAYLOAD")
        log "Sonarr Add Response: $ADD_RES"
    else
        log "Series (TVDB: $TVDB_ID) already exists in Sonarr."
    fi
}


# 3 & 4. Route based on folder structure across both raw/ and completed/
if media_exists_in "$LOCAL_ARM_COMPLETED/movies" "$MEDIA_NAME" || media_exists_in "$LOCAL_ARM_RAW/movies" "$MEDIA_NAME"; then
    log "Matched Movie folder for '$MEDIA_NAME'."
    add_movie_to_radarr

elif media_exists_in "$LOCAL_ARM_COMPLETED/tv" "$MEDIA_NAME" || media_exists_in "$LOCAL_ARM_RAW/tv" "$MEDIA_NAME" || \
     media_exists_in "$LOCAL_ARM_COMPLETED/television" "$MEDIA_NAME" || media_exists_in "$LOCAL_ARM_RAW/television" "$MEDIA_NAME"; then
    log "Matched TV folder for '$MEDIA_NAME'."
    add_series_to_sonarr

elif media_exists_in "$LOCAL_ARM_RAW" "$MEDIA_NAME" || media_exists_in "$LOCAL_ARM_COMPLETED" "$MEDIA_NAME"; then
    log "Found '$MEDIA_NAME' in flat ARM directory (no movies/tv subfolder). Detecting type..."
    if [[ "$RADARR_SEARCH_TERM" =~ \([0-9]{4}\)$ ]]; then
        add_movie_to_radarr || add_series_to_sonarr
    else
        add_series_to_sonarr || add_movie_to_radarr
    fi

else
    log "ERROR: Could not find '$MEDIA_NAME' in '$LOCAL_ARM_RAW' or '$LOCAL_ARM_COMPLETED'."
fi
