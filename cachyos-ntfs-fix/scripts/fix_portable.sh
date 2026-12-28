#!/bin/bash

# Define the device path (Check 'lsblk' to ensure it's sdc2)
DEV_PATH="/dev/sdc2"
MOUNT_POINT="/mnt/portable"

echo "Preparing mount point at $MOUNT_POINT..."
sudo mkdir -p $MOUNT_POINT

echo "Fixing NTFS state on $DEV_PATH..."
sudo ntfsfix $DEV_PATH

echo "Mounting $DEV_PATH to $MOUNT_POINT..."
# We use -o force for the ntfs3 driver to bypass journal errors
sudo mount -t ntfs3 $DEV_PATH $MOUNT_POINT -o force,uid=1000,gid=1000,umask=000

echo "-------------------------------------------------------"
echo "Portable drive is ready at $MOUNT_POINT"
