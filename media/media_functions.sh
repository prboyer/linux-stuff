linux-stuff_rip_dvd () {
	INPUT=/dev/sr0
	OUTPUT_DIR=$(realpath "$1")

	if [[ ! -d $OUTPUT_DIR ]]; then
		echo "Output directory '$OUTPUT_DIR' does not exist";
		exit 1;
	fi

	OUTPUT_FILE="$(basename "$OUTPUT_DIR" | sed 's/\s{.*}//g').480p.h265.mp4"

	echo -e "Ripping DVD from $INPUT --> $OUTPUT_DIR/$OUTPUT_FILE"

	HandBrakeCLI -i $INPUT -o "$OUTPUT_FILE" -e x265_10bit -q 20 --encoder-preset slow --format av_mp4 --subtitle-lang-list eng --audio-lang-list eng --main-feature

}


linux-stuff_get_resolution (){
	INPUT_FILE=$(realpath "$1")



}

linux-stuff_plex_get_sd_resolution_files () {
    # default mode gives a list of movies (with path relative to Plex container volume bind mount) paths that are SD films
    # supplying 1 for $3 prints a table that contains movie file path,resolution,codec,and container
    # e.g. linux-stuff_plex_get_sd_resolution_files <plex-token> <server IP> [1]

    # https://www.plexopedia.com/plex-media-server/general/plex-token/
    PLEX_TOKEN="$1"

    # https://www.plexopedia.com/plex-media-server/api/server/libraries/
    MOVIE_LIB_ID=$(curl -s -X GET "http://$2:32400/library/sections?X-Plex-Token=$1" | xmllint - --xpath "string(//Directory[@type='movie']/@key)")

    # VERBOSE Output:
    if [[ "$3" -eq 1 ]]; then
        curl -s -X GET "http://$2:32400/library/sections/$MOVIE_LIB_ID/all?X-Plex-Token=$1" | \
  xmllint --xpath "//Video/Media[@videoResolution='sd' or @videoResolution='480']/@*[name()='videoCodec' or name()='videoResolution' or name()='container'] | //Video/Media[@videoResolution='sd' or @videoResolution='480']/Part/@file" - | \
  awk -v RS=' videoResolution=' '
    NR > 1 {
      match($0, /^"([^"]*)"/, res)
      match($0, /videoCodec="([^"]*)"/, codec)
      match($0, /container="([^"]*)"/, cont)
      match($0, /file="([^"]*)"/, file)
      print file[1] "\t" codec[1] "\t" res[1] "\t" cont[1]
    }
  ' | column -t -s $'\t' -N "FILE,CODEC,RESOLUTION,CONTAINER"

    else
        curl -s -X GET "http://$2:32400/library/sections/$MOVIE_LIB_ID/all?X-Plex-Token=$1" | xmllint - --xpath "//Video/Media[@videoResolution = 'sd' or @videoResolution = '480']/Part/@file" | sed 's|^\sfile\=||'
    fi
}

linux-stuff_plex_get_file_resolution () {
    PLEX_TOKEN="$1"

    MOVIE_LIB_ID=$(curl -s -X GET "http://$2:32400/library/sections?X-Plex-Token=$1" \
        | xmllint - --xpath "string(//Directory[@type='movie']/@key)")

    # Fetch + parse XML
    DATA=$(curl -s -X GET "http://$2:32400/library/sections/$MOVIE_LIB_ID/all?X-Plex-Token=$1" | \
      xmllint --xpath "//Video/Media/@*[name()='videoCodec' or name()='videoResolution' or name()='container'] | //Video/Media/Part/@file" - | \
      awk -v RS=' videoResolution=' '
        NR > 1 {
          match($0, /^"([^"]*)"/, res)
          match($0, /videoCodec="([^"]*)"/, codec)
          match($0, /container="([^"]*)"/, cont)
          match($0, /file="([^"]*)"/, file)

          r = res[1]

          # Numeric sort key
          if      (r == "4k")   key = 2160
          else if (r == "1080") key = 1080
          else if (r == "480")  key = 480
          else if (r == "sd")   key = 360
          else                  key = 0

          print key "\t" file[1] "\t" codec[1] "\t" r "\t" cont[1]
        }
      ' | sort -k1,1nr | cut -f2-)

    # Print header + sorted data, then columnize
    {
      echo -e "FILE\tCODEC\tRESOLUTION\tCONTAINER"
      echo "$DATA"
    } | column -t -s $'\t'
}

linux-stuff_get_video_info(){
    FFPROBE_RESULT=$(ffprobe -v quiet -print_format json -show_streams "$1" | jq '.streams[] | select(.codec_type=="video") | {codec: .codec_name, width: .width, height: .height}')

    if [[ "$FFPROBE_RESULT" = "" ]]; then
        mediainfo --Inform="Video;%Format% %Width%x%Height%" "$1";
    else
    echo $FFPROBE_RESULT;
    fi;
}

linux-stuff_rip_tv_to_disc() {
    local show_name="$1"   # e.g., "The Paper"
    local season="$2"      # e.g., 1
    local start_ep="$3"    # e.g., 1
    local min_mins="$4"    # Minimum episode length in minutes (e.g., 20)
    local max_mins="$5"    # Maximum episode length in minutes (e.g., 33)
    local out_dir="$6"     # e.g., "/mnt/prb-fs-1/Media/television/The Paper (2025) {imdb-tt32159809}/Season 01"
    local dvd_dev="$7"     # e.g., "/dev/sr0"

    mkdir -p "$out_dir"
    echo "Scanning $dvd_dev for titles between ${min_mins} and ${max_mins} minutes..."

    local scan_output
    scan_output=$(HandBrakeCLI -i "$dvd_dev" --title 0 --scan 2>&1)

    local titles=()
    while IFS= read -r line; do
        [[ -n "$line" ]] && titles+=("$line")
    done < <(
        printf '%s\n' "$scan_output" | awk -v min="$min_mins" -v max="$max_mins" '
            /^\+ title [0-9]+:/ {
                match($0, /[0-9]+/)
                t = substr($0, RSTART, RLENGTH)
            }
            /duration:/ {
                match($0, /[0-9]{2}:[0-9]{2}:[0-9]{2}/)
                dur = substr($0, RSTART, RLENGTH)
                split(dur, d, ":")
                mins = (d[1] * 60) + d[2] + (d[3] / 60)
                if (mins >= min && mins <= max && dur != prev_dur) {
                    print t
                    prev_dur = dur
                }
            }
        '
    )

    if [ ${#titles[@]} -eq 0 ]; then
        echo "No titles found matching ${min_mins}-${max_mins} minutes."
        echo "--- Last 10 lines of HandBrakeCLI scan ---"
        printf '%s\n' "$scan_output" | tail -n 10
        return 1
    fi

    echo "Found matching titles: ${titles[*]}"
    local ep="$start_ep"

    for t in "${titles[@]}"; do
        local s_pad=$(printf "%02d" "$season")
        local e_pad=$(printf "%02d" "$ep")
        local out_file="${out_dir}/${show_name} - s${s_pad}e${e_pad}.mp4"

        echo "Ripping DVD Title $t -> $out_file"
        HandBrakeCLI -i "$dvd_dev" \
            -t "$t" \
            -o "$out_file" \
            -e x265 -q 20 --encoder-preset medium \
            --all-audio --all-subtitles

        ((ep++))
    done
}
