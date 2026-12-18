# Media Server Documentation
## Setup
1. Install the required packages (using `dnf`,`apt` or the package manage for your system)
    ```bash
    # List of packages needed by the Linux system
    PACKAGES=(
        tmux
        libdvdcss
        makemkv
        mediainfo
        lsdvd
        ffmpeg
        dvdbackup
        HandBrake
        vlc
    );

    # RHEL|Fedora
    sudo dnf install -y https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm

    sudo dnf install -y rpmfusion-free-release-tainted;

    sudo dnf install -y $PACKAGES

    # Debian|Ubuntu
    sudo apt update -y && sudo apt install -y $PACKAGES;
    ```
1. Launch a new `tmux` session to run your media commands in so that if your SSH session to the server is disconnected, your running processes are not terminated
1. In the `tmux` session, import the `media_functions.sh` to your shell via:
    ```bash
    source media_functions.sh
    ```
    1. Once imported, you can call functions from within the `media_functions.sh` file from your shell



# Manually send movie to Radarr from Tdarr container via `curl`
```bash
curl -X POST -H "Content-Type: application/json" -H "X-Api-Key: $API" -d "{\"name\": \"DownloadedMo
viesScan\", \"path\" : \"$MOVIE\"}" http://192.168.68.72:8667/api/v3/command
```
