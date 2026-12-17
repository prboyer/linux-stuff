#!/usr/bin/env bash
set -euo pipefail

TITLE="${1:-}"
BODY="${2:-}"
LOG_FILE="/home/arm/logs/arr_import.log"

# --- CONFIGURATION ---
LOCAL_ARM_MEDIA="/home/arm/media/completed"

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

# Helper: returns 0 if a folder OR any matching media file exists in the target directory
media_exists_in() {
    local base_dir="$1"
    local name="$2"
    [[ -d "$base_dir/$name" ]] || compgen -G "$base_dir/$name.*" >/dev/null 2>&1
}

# 3. Handle Movies (Radarr)
if media_exists_in "$LOCAL_ARM_MEDIA/movies" "$MEDIA_NAME"; then
    log "Matched Movie in '$LOCAL_ARM_MEDIA/movies'. Checking Radarr library for '$RADARR_SEARCH_TERM'..."

    LOOKUP_JSON=$(curl -sG "$RADARR_URL/api/v3/movie/lookup" \
        -H "Host: localhost:7878" \
        -H "X-Api-Key: $RADARR_API_KEY" \
        --data-urlencode "term=$RADARR_SEARCH_TERM")

    FIRST_MATCH=$(echo "$LOOKUP_JSON" | jq '.[0] // empty')

    if [[ -z "$FIRST_MATCH" ]]; then
        log "WARNING: No Radarr match found for '$RADARR_SEARCH_TERM'."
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

# 4. Handle TV Shows (Sonarr)
elif media_exists_in "$LOCAL_ARM_MEDIA/tv" "$MEDIA_NAME"; then
    log "Matched TV show in '$LOCAL_ARM_MEDIA/tv'. Checking Sonarr library for '$SONARR_SEARCH_TERM'..."

    LOOKUP_JSON=$(curl -sG "$SONARR_URL/api/v3/series/lookup" \
        -H "Host: localhost:8989" \
        -H "X-Api-Key: $SONARR_API_KEY" \
        --data-urlencode "term=$SONARR_SEARCH_TERM")

    FIRST_MATCH=$(echo "$LOOKUP_JSON" | jq '.[0] // empty')

    if [[ -z "$FIRST_MATCH" ]]; then
        log "WARNING: No Sonarr match found for '$SONARR_SEARCH_TERM'."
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

else
    log "ERROR: Could not find '$MEDIA_NAME' (folder or file) in '$LOCAL_ARM_MEDIA/movies' or '$LOCAL_ARM_MEDIA/tv'."
fi
