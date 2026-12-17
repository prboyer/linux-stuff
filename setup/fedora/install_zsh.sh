#! /bin/bash

# Install ZSH shell
sudo dnf install -y zsh

# Copy .zshrc file from .env/
echo "Copy .zshrc"
cp -vf ../.zshrc /home/$USER/.zshrc
if [[ $? == 0 ]]; then
        echo "success"
fi

# Install Oh-My-ZSH
sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended

# Install fonts
if [ ! -d /usr/local/share/fonts ]; then
    sudo mkdir /usr/local/share/fonts;
fi

sudo tar -xzf ./NerdFont_Powerlevel10k.tar.gz -C /usr/local/share/fonts/ && sudo fc-cache -fv 1>/dev/null

# Install Powerlevel10k theme
git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/themes/powerlevel10k"

## Configure Powerlevel10k
# Set Powerlevel10k as the active theme in the .zshrc file
sed -i 's|ZSH_THEME=.*$|ZSH_THEME=powerlevel10k/powerlevel10k|' /home/$USER/.zshrc

# Install Z Oxide
sudo dnf install -y zoxide fzf
zoxide init zsh >> /home/$USER/.zshrc

# Set user's logon shell to ZSH
sudo usermod --shell /usr/bin/zsh $USER

echo "ZSH installation complete! Your logon shell has been set to '/usr/bin/zsh'. The next time you log on, you will be prompted to run the Powerlevel10k configuration wizard.";