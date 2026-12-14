#!/usr/bin/env bash
set -euo pipefail

TITLE="${1:-}"
BODY="${2:-}"
LOG_FILE="/home/arm/logs/arr_import.log"

# --- CONFIGURATION ---

# Path to ARM's completed folder AS SEEN BY RADARR & SONARR
ARR_ARM_COMPLETED="/var/arm/media/completed"

# Path to ARM's completed folder AS SEEN BY ARM
LOCAL_ARM_COMPLETED="/home/arm/media/completed"

RADARR_URL="http://radarr:7878"
# RADARR_API_KEY="YOUR_RADARR_API_KEY"
RADARR_ROOT_FOLDER="/mnt/prb-fs-1/Media/movies"   # Final Plex movies root folder inside Radarr
RADARR_QUALITY_PROFILE=1                  # Usually 1 = Any (verify via /api/v3/qualityprofile)

SONARR_URL="http://sonarr:8989"
# SONARR_API_KEY="YOUR_SONARR_API_KEY"
SONARR_ROOT_FOLDER="/mnt/prb-fs-1/Media/television"       # Final Plex TV root folder inside Sonarr
SONARR_QUALITY_PROFILE=1                  # Usually 1 = Any (verify via /api/v3/qualityprofile)

IMPORT_MODE="Move"                        # "Move" or "Copy"
# ---------------------

log() {
    echo "[$(date)] $1" >> "$LOG_FILE"
}

log "Triggered | Title: '$TITLE' | Body: '$BODY'"

# Only proceed on transcode completion
if [[ "$BODY" != *"transcode complete"* ]]; then
    log "Skipping non-transcode event."
    exit 0
fi

# Extract the media folder name from $BODY
MEDIA_NAME=$(echo "$BODY" | sed -E 's/[[:space:]]*transcode complete.*//I' | xargs)

# Fallback to $1 if $BODY didn't contain the title prefix
if [[ -z "$MEDIA_NAME" || "$MEDIA_NAME" == "ARM notification" ]]; then
    MEDIA_NAME=$(echo "$TITLE" | xargs)
fi

# Strip trailing year in parentheses like " (1995)" for cleaner Sonarr searches
SEARCH_TERM=$(echo "$MEDIA_NAME" | sed -E 's/\s*\([0-9]{4}\)\s*$//')

log "Parsed Media Name: '$MEDIA_NAME' (Clean search term: '$SEARCH_TERM')"

# Ensure jq is installed before running API lookups
if ! command -v jq >/dev/null 2>&1; then
    log "ERROR: 'jq' is not installed in the ARM container. Cannot parse lookup responses."
    exit 1
fi

# 1. Handle Movies (Radarr)
if [ -d "$LOCAL_ARM_COMPLETED/movies/$MEDIA_NAME" ]; then
    TARGET_PATH="$ARR_ARM_COMPLETED/movies/$MEDIA_NAME"
    log "Matched Movie folder. Checking Radarr library for '$MEDIA_NAME'..."

    LOOKUP_JSON=$(curl -sG "$RADARR_URL/api/v3/movie/lookup" \
        -H "Host: localhost:7878" \
        -H "X-Api-Key: $RADARR_API_KEY" \
        --data-urlencode "term=$MEDIA_NAME")

    FIRST_MATCH=$(echo "$LOOKUP_JSON" | jq '.[0] // empty')

    if [[ -z "$FIRST_MATCH" ]]; then
        log "WARNING: No Radarr match found for '$MEDIA_NAME'. Proceeding to scan anyway."
    else
        TMDB_ID=$(echo "$FIRST_MATCH" | jq '.tmdbId')
        EXISTING=$(curl -s "$RADARR_URL/api/v3/movie?tmdbId=$TMDB_ID" \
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
                    monitored: false,
                    addOptions: { searchForMovie: false }
                }')

            ADD_RES=$(curl -s -X POST "$RADARR_URL/api/v3/movie" \
                -H "Host: localhost:7878" \
                -H "X-Api-Key: $RADARR_API_KEY" \
                -H "Content-Type: application/json" \
                -d "$ADD_PAYLOAD")
            log "Radarr Add Response: $ADD_RES"
        else
            log "Movie (TMDB: $TMDB_ID) already exists in Radarr."
        fi
    fi

    log "Triggering Radarr import scan: $TARGET_PATH"
    SCAN_RES=$(curl -s -X POST "$RADARR_URL/api/v3/command" \
        -H "Host: localhost:7878" \
        -H "X-Api-Key: $RADARR_API_KEY" \
        -H "Content-Type: application/json" \
        -d "{\"name\": \"DownloadedMoviesScan\", \"path\": \"$TARGET_PATH\", \"importMode\": \"$IMPORT_MODE\"}")
    log "Radarr Scan Response: $SCAN_RES"

# 2. Handle TV Shows (Sonarr)
elif [ -d "$LOCAL_ARM_COMPLETED/tv/$MEDIA_NAME" ]; then
    TARGET_PATH="$ARR_ARM_COMPLETED/tv/$MEDIA_NAME"
    log "Matched TV folder. Checking Sonarr library for '$SEARCH_TERM'..."

    LOOKUP_JSON=$(curl -sG "$SONARR_URL/api/v3/series/lookup" \
        -H "Host: localhost:8989" \
        -H "X-Api-Key: $SONARR_API_KEY" \
        --data-urlencode "term=$SEARCH_TERM")

    FIRST_MATCH=$(echo "$LOOKUP_JSON" | jq '.[0] // empty')

    if [[ -z "$FIRST_MATCH" ]]; then
        log "WARNING: No Sonarr match found for '$SEARCH_TERM'. Proceeding to scan anyway."
    else
        TVDB_ID=$(echo "$FIRST_MATCH" | jq '.tvdbId')
        EXISTING=$(curl -s "$SONARR_URL/api/v3/series?tvdbId=$TVDB_ID" \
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
                    monitored: false,
                    seasonFolder: true,
                    addOptions: { searchForMissingEpisodes: false }
                }')

            ADD_RES=$(curl -s -X POST "$SONARR_URL/api/v3/series" \
                -H "Host: localhost:8989" \
                -H "X-Api-Key: $SONARR_API_KEY" \
                -H "Content-Type: application/json" \
                -d "$ADD_PAYLOAD")
            log "Sonarr Add Response: $ADD_RES"
        else
            log "Series (TVDB: $TVDB_ID) already exists in Sonarr."
        fi
    fi

    log "Triggering Sonarr import scan: $TARGET_PATH"
    SCAN_RES=$(curl -s -X POST "$SONARR_URL/api/v3/command" \
        -H "Host: localhost:8989" \
        -H "X-Api-Key: $SONARR_API_KEY" \
        -H "Content-Type: application/json" \
        -d "{\"name\": \"DownloadedEpisodesScan\", \"path\": \"$TARGET_PATH\", \"importMode\": \"$IMPORT_MODE\"}")
    log "Sonarr Scan Response: $SCAN_RES"

else
    log "ERROR: Could not find '$MEDIA_NAME' in '$LOCAL_ARM_COMPLETED/movies' or '$LOCAL_ARM_COMPLETED/tv'."
fi
