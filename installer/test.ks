# Used only by the automatic test on GitHub: answers every installer question, then restarts, as a person would.
# THIS ERASES THE DISK. It is never put inside the installer itself.
lang en_GB.UTF-8
keyboard gb
timezone Europe/London --utc
network --bootproto=dhcp
zerombr
clearpart --all --initlabel --disklabel=gpt
autopart --type=btrfs
bootc --source-imgref registry:ghcr.io/vhizi/orrery:known-good --target-imgref ghcr.io/vhizi/orrery:known-good
rootpw --lock
user --name=tester --password=orrery-test --plaintext --groups=wheel
reboot
%include /usr/share/anaconda/post-scripts/orrery-labels.ks
