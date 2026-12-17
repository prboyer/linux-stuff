# Media Ripping Guide
> [!WARNING]
>
> **Disclaimer**
>
>This software is intended to assist users in organizing and managing media for personal use. Only use media that you own and are legally permitted to copy, back up, or stream.
>
>Do not use this software to obtain, distribute, share, or reproduce copyrighted works without authorization from the copyright holder. The author assumes no responsibility for misuse of this software or for any copyright infringement committed by its users.

**Media Resolution**

A quick note about media resolutions- when you hear people talk about *1080*, *HD*, *UHD*, *4K*, etc.they are commenting on the height of a given video in pixels. See [the diagram](https://www.winxdvd.com/resource/dvd-resolution-480p.htm) below for a visual representation:
![Video Resolutions Diagram](img/dvd-resolution.jpg)

Here's a table to also help try clarify the noise around different resolution shorthand terms and what they're really trying to explain:

|Term|Common name|Pixel dimensions (WxH)|Alias|
|:---|:---|:---|:---|
|SD|Standard Definition|720 x480|*DVD quality*|
|HD|High Definition|1280x720|720p|
|Full HD|Full High Definition|1920x1080|1080p|
|QHD / Quad HD\*|Quad High Definition|2560x1440|1440p, *2K*|
|UHD|Ultra High Definition|3840x2160|2160p, *4K*|
|8K UHD|Eight Thousand|7680x4320|4320p|

*\*Quad HD is not a universal standard — in some contexts it means QHD 1440p, in others it’s used loosely for 4K*

Another consideration (although less relevant in today's era of digital media) is interlaced vs progressive scanned content. This is what the *p* in the different resolutions indicate. Sometimes, you will see content (primarily broadcast television) that is *720i* or, more commonly, *1080i*. These are interlaced video streams and trade off visual integrity for smaller file size / reduced bandwidth. See a visual example below:
![Interlaced vs Progressive Scanned Conent](img/interlaced-v-progressive.jpg)

> [!TIP]
> Should you need to check a video file's resolution or encoding, you can use the `linux-stuff_get_video_info()` function in the `media_functions.sh` file. Simply pass the path of the video file to the function and it will return the approximate resolution and codec in JSON format
> ```bash
> linux-stuff_get_video_info get_video_info /mnt/prb-fs-1/Media/movies/Jurassic\ Park\ \(1993\)\ {imdb-tt0107290}/Jurassic\ Park\ \(1993\)*.mp4"
>
> { "codec": "h264", "width": 720, "height": 460 }
> ```

## Automatic Ripping (Machine)
*Because who has time to babysit spinning discs?*

> The [A.R.M. (Automatic Ripping Machine)](https://b3n.org/automatic-ripping-machine/) detects the insertion of an optical disc, identifies the type of media, and autonomously performs the appropriate action:
> - DVD / Blu-ray -> Rip with MakeMKV and Transcode with Handbrake
> - Audio CD -> Rip and Encode to FLAC and Tag the files if possible
> - Data Disc -> Make an ISO backup
> It runs on Linux, it’s completely headless and fully automatic requiring no interaction or manual input to complete its tasks (other than inserting the disk).  Once it completes a rip it ejects the disc for you and you can pop in another one.

### Setup
The [Automatic Ripping Machine (A.R.M.) GitHub repository](https://github.com/automatic-ripping-machine/automatic-ripping-machine) provides [instructions for installing via Docker](https://github.com/automatic-ripping-machine/automatic-ripping-machine/wiki/docker). Read these for more details, but my implementation will be summarized here:

1. Create a symbolic link to `../containers/media-stack` in `/srv/docker/` on your server. Make sure that the _docker_ group is granted access to the directory.
    ```bash
    ln -s -t /srv/docker/ $(realpath ../containers/media-stack);
    chgrp -R docker /srv/docker/media-stack;
    ```
1. Confirm the host firewall is open on _TCP/8666_
1. Configure [Apprise Discord notifications](https://github.com/caronc/apprise/wiki/Notify_discord) in the `../containers/media-stack/arm/config/apprise.yaml` file. More information available at [https://appriseit.com/services/discord/](https://appriseit.com/services/discord/)
    1. Start by creating a new Discord server (if you don't already have one) and creating a new channel for webhook notifications to land
    1. Next [enable webhooks on the selected channel](https://support.discord.com/hc/en-us/articles/228383668-Intro-to-Webhooks) by creating a new bot and copying the corresponding webhook URL
        ![Discord Webhook](img/Discord_ARMWebhookSetup.png)
    1. Add the webhook configuration to the `../containers/media-stack/arm/config/apprise.yaml` file by specifying the appropriate values for both the `DISCORD_WEBHOOK_ID` and `DISCORD_TOKEN` variables
        > The webhook will end up looking something like this: `https://discordapp.com/api/webhooks/4174216298/JHMHI8qBe7bk2ZwO5U711o3dV_js`
        >
        > This effectively equates to: `https://discordapp.com/api/webhooks/{WebhookID}/{WebhookToken}`
        >
        > The last part of the URL you’re given make up the 2 tokens you need to send notifications with. With respect to the above example the tokens are as follows:
        >
        > WebhookID is `4174216298`
        > WebhookToken is `JHMHI8qBe7bk2ZwO5U711o3dV_js`

1. Follow the instructions to [get an OMDB API Key](https://b3n.org/automatic-ripping-machine/#h-get-an-omdb-api-key) and store it in the `OMDB_API_KEY` variable in the `../containers/media-stack/arm/config/arm.yaml` configuration file
1. Set the `SKIP_TRANSCODE: true` variable in the `../containers/media-stack/arm/config/arm.yaml` configuration file so that ARM **only** rips the disc and lets _Tdarr_ handle the transcoding.
    > [!TIP]
    > ARM rips MKVs to `/home/arm/media/completed/` (as seen from inside the container) when `SKIP_TRANSCODE: true` is set.
1. Start just the _automatic-ripping-machine_ service from the _media-stack_ in Docker-Compose
    ```bash
    docker-compose up -d automatic-ripping-machine
    ```
1. Insert a disc to your disc drive, and the process will begin. The in-progres rip will be saved to `../containers/media-stack/arm/media/raw/`. You can monitor the progress at [http://localhost:8666](http://localhost:8666).
    1. ~~After the rip is complete, the transcoding process will start (the codec and `HandBrakeCLI` settings are configured in the `../containers/media-stack/arm/config/arm.yaml` file). The in-progress transcoding files are stored in `../containers/media-stack/arm/media/transcode/`.~~
    1. The final product is saved to `/home/arm/media/completed/` (as seen from inside the container)
1. When the ripping process is finished, the disc will automatically be ejected from the drive. At this point, you can insert another disc and the process will start over. The container is capable of ripping and transcoding simultaneously and working through a backlog of media so that you may rip many discs to create a queue instead of waiting for each disc to be read and transcoded sequentially.

Test the post-rip script
```bash
docker exec -u arm -it <arm_container_name> /bin/bash /etc/arm/config/post_rip.sh "ARM notification" "Public Enemies (2009) rip complete"
```

## Manual Ripping
*But like seriously, why?* Well life is hard, and sometimes things don't rip cleanly/easily.

### Movies
Each movie should get a directory created with it's title, year of release, and *IMDB ID* in the name. This helps Plex keep the library organized and aids the media agent with content matching. The Plex documentation goes further in-depth on [the folder structure of the movie library](https://support.plex.tv/articles/naming-and-organizing-your-movie-media-files/) and [how to handle multiple versions / resolutions of the same movie](https://support.plex.tv/articles/200381043-multi-version-movies/).

1. Using the critically acclaimed film [*Big Buck Bunny (2008)*](https://www.imdb.com/title/tt1254207/) as an example, a directory in the Plex media library should be created as follows to contain the ripped video file
    ```bash
    # Template: <Movie Title>\ \(<Release Year>)\ {<IMDB-ID>}
    mkdir Big\ Buck\ Bunny\ \(2008\)\ {imdb-tt1254207};

    # Or, if you don't want to deal with escape characters
    mkdir "Big Buck Bunny (2008) {imdb-tt1254207}
    ```
    The *IMDB ID* can be obtained from the IMDB URL for the film: [https://www.imdb.com/title/tt1254207/](https://www.imdb.com/title/tt1254207/)

1. Now that the movie's directory has been created, we're ready to rip the movie from the disc to the directory that was just created. The movie file should include the title, year of release, resolution and codec in the name. For example:
    ```plaintext
    Big Buck Bunny (2008).1080p.h264.mp4
    ```
    1. **Option 1:** Use `HandBrakeCLI` to rip the disc and encode the file on write

        - DVDs
            ```bash
            # Ripping discs to H.265 MP4 files
            HandBrakeCLI -i /dev/sr0 -o ./Big\ \Buck\ Bunny\ \(2008\).1080p.h265.mp4 -e x265 -q 22 --encoder-preset fast --format av_mp4 --subtitle-lang-list eng --audio-lang-list eng --main-feature
            ```
        - Blu Rays
            ```bash
            # Ripping Blu Rays to H.265 MKV files
            HandBrakeCLI -i /dev/sr0 -o ./Big\ \Buck\ Bunny\ \(2008\).1080p.h265.mkv -f av_mkv -e x265_10bit -q 22 --encoder-preset fast --all-audio -E copy --audio-fallback ac3 --all-subtitles
            ```
    1. **Option 2:** If the `HandBrakeCLI` binary isn't able to rip the disc / is taking too long you can use `makemkvcon` to rip the disc as a `.MKV` file and then encode once the rip is complete.
        ```bash
        makemkvcon mkv dev:/dev/sr0 all /tmp/output.mp4

        HandBrakeCLI -i /tmp/output.mp4 -o ./Big\ \Buck\ Bunny\ \(2008\).1080p.h265.mp4 -e x265 -q 22 --encoder-preset fast --format av_mp4 --subtitle-lang-list eng --audio-lang-list eng
        ```

    1. **Option 3:** VLC Media Player GUI
        1. Launch the VLC Media Player GUI as an X window over an SSH session from `tmux` (initiated using the `-X` parameter, and using `/usr/bin/ssh` instead of `ssh.exe` if on a Windows/WSL client)
            ```bash
            vlc 1>/dev/null &
            ```
        1. Open the disc in VLC Media Player
            ![Open Disc in VLC Media Player](img/VLC_open_disc.png)
        1. In the *Open* menu, select the disc type, enable the _No disc menus_ option, and then click the *Convert* button
            ![VLC Media Player Open Disc Menu](img/VLC_open_menu_convert.png)
        1. In the _Convert_ menu, select the _Profile_ and then set the destination file path. Finally click *Start* to begin the rip.
            ![VLC Media Player Convert Menu](img/VLC_open_menu_convert.png)

1. Some rips (like 4K Blu Rays) can be quite large. If you're not worried about quality loss, you can compress the large video files using `HandBrakeCLI`.
    ```bash
    HandBrakeCLI -i "input.mkv" -o "output.mp4" -f av_mkv -e x265_10bit -q 18 --encoder-preset slow --encoder-profile main10 --all-audio -E copy --audio-fallback ac3 --all-subtitles
    ```

### Television Shows
Telvision shows need to be stored with their season and episode numbers for correct indexing on Plex. Follow the [naming convention in the Plex documentation](https://support.plex.tv/articles/naming-and-organizing-your-tv-show-files/) when creating a media library folder tree.

1. Sometimes you may want to do an initial scan of the disc to see all titles and their durations to ensure you are only ripping the actual episodes instead of bonus features. You can list the titles of the disc after doing an initial scan via:
    ```bash
    # May need to include the '--no-dvdnav' parameter to skip DVD navigation menus from being analyzed

    HandBrakeCLI -i /dev/sr0 --title 0 --scan 2>&1 | grep -E "^\+ title|duration:"
    ```
1. If for some reason you only need to rip an single episode from the disc, you can specify that title index to `HandBrakeCLI` via the `--title`` parameter. However, most often you'll be ripping the entire disc (discussed in the next step).
    ```bash
    HandBrakeCLI -i /dev/sr0 --title 2 -o /tmp/episode2.mp4 -e x265 -q 20 --encoder-preset medium --all-audio --all-subtitles;
    ```
1. **Option 1:** Source the `media_functions.sh` script in your shell and use the `linux-stuff_rip_tv_to_disc()` function to rip the TV episodes and encode them on write using `HandBrakeCLI`. Sometimes this method can fail / be extremely slow and resorting to **Option 2** is recommended.
    ```bash
    # Source the functions file
    source media_functions.sh

    ## Invoke the 'linux-stuff_rip_tv_to_disc()' function ##
    : '
    # Documentation of the arguments consumed by the 'linux-stuff_rip_tv_to_disc()' function
    local show_name="$1"   # e.g., "The Paper"
    local season="$2"      # e.g., 1
    local start_ep="$3"    # e.g., 1
    local min_mins="$4"    # Minimum episode length in minutes (e.g., 20)
    local max_mins="$5"    # Maximum episode length in minutes (e.g., 33)
    local out_dir="$6"     # e.g., "/mnt/prb-fs-1/Media/television/The Paper (2025) {imdb-tt32159809}/Season 01"
    local dvd_dev="$7"     # e.g., "/dev/sr0"
    '

    # For half-hour shows, invoke with:
    linux-stuff_rip_tv_to_disc "Show Name" 1 1 20 26 "/media/tv/Show Name/Season 01" /dev/sr0

    #For onr hour shows, use:
    linux-stuff_rip_tv_to_disc "Show Name" 1 1 40 50 "/media/tv/Show Name/Season 01" /dev/sr0
    ```
1. **Option 2:** If directly reading the disc and encoding the file on write is taking too long, the process needs to be broken down into two steps.
    1. Use `makemkvcon` to rip all the titles from the disc as `.mkv` files
        ```bash
        # Rip all the titles from the disc to MKV files
        makemkvcon mkv disc:0 all <output path>

        # Use the '--minlength' parameter to exclude extra features, etc. The integer represents the minimum title length in minutes
        makemkvcon --minlength=600 mkv disc:0 all /tmp/mkv_rip
        ```
    1. After the titles from the disc have been ripped as `.mkv` files, then use `HandBrakeCLI` to encode them as `.mp4` files as a batch process
        ```bash
        for f in /mkv_rip/*.mkv; do
            base=$(basename "$f" .mkv)
            HandBrakeCLI -i "$f" -o "/tmp/${base}.mp4" -e x265 -q 20 --encoder-preset medium -a 1 -E copy --subtitle scan --subtitle-burned=none
        done
        ```
    1. After the `.mkv` --> `.mp4` conversion is complete, don't forget to go back and delete the `.mkv` files so that you aren't storing duplicate copies of the same content

## \*arr App Post-Processing
The _media-stack_ Docker-Compose project is configured with [Tdarr](https://tdarr.io/) for distributed transcoding; [Radarr](https://radarr.video/) and [Sonarr](https://sonarr.tv/) for movie and television media processing/managements. This will help automate the process of transcoding, file naming and management, metadata gathering, and importing into Plex.

### Tdarr Transcoding
#### Tdarr Server
1. Tdarr has a server/worker node architecture. Make sure that the firewall on the server is open on **both** *8265/TCP (web UI)* and *8266/TCP (server)*
1. Log in to the web UI ([http://localhost:8265](http://localhost8265)) and complete basic setup
    1. Create a new _Movies_ library
        1. Set the library _Source_ to the output path for the MKV files created via ARM disc rips: `/mnt/prb-fs-1/Media/.transcode/inbox/movies`
        1. Set the _Transcode cache_ path to `/mnt/prb-fs-1/Media/.transcode/tmp`
        1. Set the _Output Folder_ to `/mnt/prb-fs-1/Media/.transcode/outbox/movies`
    1. On the Tdarr homepage, go to the _Nodes_ section and add atleast 1 CPU for both the _Transcode_ and _Health check_ operations. Without assigning resources, no action will be taken on files identified by Tdarr.
    1. [Create a Discord webhook](https://support.discord.com/hc/en-us/articles/228383668-Intro-to-Webhooks) and configure it in the Tdarr _Options\Notifications_ menu. Select notifications for:
        - Node connect/disconnect
        - Cache Full
        - Transcode Success
        - Transcode Error
        - Health Check Error
        - Review Required
        - Server Update Ready
#### Tdarr Node
1. Mount prb-fs-1 NFS Share
    ```bash
    echo "192.168.68.70:/volume1/Media /mnt/prb-fs-1/Media  nfs defaults 0 0" | sudo tee -a /etc/fstab
    ```
1. Generate a new API key in the Tdarr web UI and set the `apiKey` environment variable value in `../containers/tdarr-node/docker-compose.yaml`


---

1. Confirm that both applications have started by bringing up the full Docker-Compose project in `../containers/media-stack`:
```bash
docker-compose up -d
```

1. On first start, both Radarr and Sonarr will require you to set and administrator login and password. After doing so, you will also need to obtain the API key for each application (under the _Settings\General\\_ menu) and save them to `../containers/media-stack/secrets.env`
    ```plaintext
    RADARR_API_KEY=
    SONARR_API_KEY=
    ```
1. Configure the _Media Management_ settings to ensure that files are named the same way when imported
    1. Radarr
        ![Radarr Naming](./img/Radarr_Naming.png)
        ![Radarr File Management](./img/Radarr_FileManagement.png)

    1. Sonarr
        ![Sonarr Naming](./img/Sonarr_EpisodeNaming.png)

1. Next you need to configure the existing media library on _prb-fs-1_ within the application. Do this from the _Library Import_ menu
    1. When importing, you can **disable** the _Monitoring_ option as this is a feature used in conjunction with torrenting

1. Go to the _Settings\Connect_ menu in each applicatino and configure and authenticate a connection to your Plex Media Server


### Automatic Import of ARM Transcoded Content
1. Create a hardlink of the `../containers/media-stack/post_transcode_arr_import.sh` script in the `../containers/media-stack/arm/` directory and ensure that the file is executable
    ```bash
    chmod a+x $(realpath ../containers/media-stack/post_transcode_arr_import.sh);
    ln $(realpath ../containers/media-stack/post_transcode_arr_import.sh) $(realpath ../containers/media-stack/arm/);
    ```
1. After a file finishes transcoding, the `post_transcode_arr_import.sh` will execute and import the media to either Radarr/Sonaar and copy the content from the `../containers/media-stack/arm/media/completed/` directory to an appropriate folder on _prb-fs-1_ in the _Media_ NFS share.

