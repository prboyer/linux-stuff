# Fedora Server Setup Instructions

These are the steps that were taken to setup the server

1. Set the hostname of the system with `hostnamectl`
1. Set the system chasis type with `hostnamectl`
1. **Optional:** Connect to network (WiFi) from terminal
    ```bash
    # List available WiFi networks
    nmcli device wifi list

    # Connect to network
    read -s -p 'Wifi Password: ' WIFI_PASSWORD;
    nmcli device wifi "<SSID>" password $WIFI_PASSWORD

    # Disconnect Network - get interface name, then use 'disconnect' command
    nmcli device status;
    nmcli device disconnect wlp2s0
    ```
1. Run `sudo dnf update -y` to update sources
1. Change permissions on `/srv/` directory
    ```bash
    sudo chgrp $USER /srv;
    sudo chmod g+rwx, g+s /srv;
    ```
1. Install Docker and Docker-Compose
    ```bash
    sudo dnf install -y docker docker-compose
    sudo groupmod -a -U docker $USER
    ```
    1. Sign out and sign back in to re-apply the group membership change.
1. Firewall rules.
    ```bash
    # plex
    sudo firewall-cmd --permanent --zone=FedoraServer --add-port=32400/tcp

    # homepage
    sudo firewall-cmd --permanent --zone=FedoraServer --add-port=80/tcp
    sudo firewall-cmd --permanent --zone=FedoraServer --add-port=443/tcp
    sudo firewall-cmd --permanent --zone=FedoraServer --add-port=3000/tcp

    # automatic-ripping-machine
    sudo firewall-cmd --permanent --zone=FedoraServer --add-port=8666/tcp

    # radarr
    sudo firewall-cmd --permanent --zone=FedoraServer --add-port=8667/tcp

    # sonarr
    sudo firewall-cmd --permanent --zone=FedoraServer --add-port=8668/tcp
    ```

## PiHole Widget Setup
See:
- https://github.com/gethomepage/homepage/discussions/3152
- https://github.com/gethomepage/homepage/discussions/3152#discussioncomment-8859550


## Setup NSS Share for Plex
1. Install utils
    ```bash
    sudo dnf install -y nfs-utils
    ```
1. Create mount point. Not needed to rip
    ```bash
    sudo mkdir /mnt/prb-fs-1
    ```
1. Enable Synology NFS mounting for server IP. See: https://share.google/aimode/HM0PgaUV3kNbb1L67

1. Mount NFS Share
    ```bash
    echo "192.168.68.70:/volume1/Media /mnt/prb-fs-1/Media  nfs defaults 0 0" | sudo tee -a /etc/fstab
    ```
## TMUX Setup
1. Install the `tmux` package on your system
    ```bash
    # Ubuntu|Debian
    sudo apt install -y tmux;

    # Fedora|RHEL
    sudo dnf install -y tmux;
    ```
1. Install the [Tmux Plugin Manager](https://github.com/tmux-plugins/tpm) from GitHub via a `git clone` command
    ```bash
    git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
    ```
1. Append this configuratin string to your `~/.tmux.conf` file
    ```bash
    cat <<'EOF' >> ~/.tmux.conf
    # List of plugins
    set -g @plugin 'tmux-plugins/tpm'
    set -g @plugin 'tmux-plugins/tmux-sensible'

    # Other examples:
    # set -g @plugin 'github_username/plugin_name'
    # set -g @plugin 'github_username/plugin_name#branch'
    # set -g @plugin 'git@github.com:user/plugin'
    # set -g @plugin 'git@bitbucket.com:user/plugin'

    # Initialize TMUX plugin manager (keep this line at the very bottom of tmux.conf)
    run '~/.tmux/plugins/tpm/tpm'
    EOF
    ```
    1. Use the command above to initialize a **new** Tmux configuration file to start from scratch. Otherwise, copy the existing file from this repository into the user's home directory:
        ```bash
        cp -f ../.env/.tmux.conf /home/$USER/
        ```
1. If `tmux` was already active when the changes were made, reload the configuration via:
    ```bash
    # type this in terminal if tmux is already running
    tmux source ~/.tmux.conf
    ```
### Installing Plugins
1. Add new plugin to `~/.tmux.conf` with `set -g @plugin '...'`
1. Press `prefix + I` (capital i, as in Install) to fetch the plugin.
> [!TIP]
> The `prefix` key is _CTRL+B_ by default

**Plugins to Install**
- [tmux-autoreload](https://github.com/b0o/tmux-autoreload)
- [tmux-resurrect](https://github.com/tmux-plugins/tmux-resurrect)
- ~~[tmux-powerline](https://github.com/erikw/tmux-powerline)~~