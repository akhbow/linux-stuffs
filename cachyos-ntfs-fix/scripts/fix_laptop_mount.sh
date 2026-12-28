#!/bin/bash
sudo pacman -S --needed --noconfirm ntfs-3g

sudo mkdir -p /mnt/data_laptop

# Clear the NTFS dirty state so the partitions can be mounted.
sudo ntfsfix /dev/sda1

sudo umount /mnt/data_laptop 2>/dev/null
# Use umask=000 to give all users full access on the temporary mount.
sudo mount -t ntfs-3g /dev/sda1 /mnt/data_laptop -o uid=1000,gid=1000,umask=000

# Persistent mounts in /etc/fstab
# Removes old entries to prevent duplicates and adds fresh config
sudo sed -i '/6CF2A2EFF2A2BD28/d' /etc/fstab
echo "UUID=6CF2A2EFF2A2BD28 /mnt/data_laptop ntfs-3g defaults,nofail,uid=1000,gid=1000,umask=000 0 0" | sudo tee -a /etc/fstab

echo "Laptop Mounting Complete."
