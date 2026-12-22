# The last step of every install: give files their proper SELinux labels.
# The installer creates accounts with tools that can't see SELinux inside the new system, so /etc/passwd,
# /etc/shadow and their lock file end up with a general label. SELinux then stops rpm-ostree from starting.
# If this fails the install fails, because the result couldn't be trusted to update itself.
%post --erroronfail --log=/var/log/orrery-labels.log
setfiles -F -v /etc/selinux/targeted/contexts/files/file_contexts /etc /var/home /var/roothome
code=$?
echo "setfiles finished with exit code $code"
exit "$code"
%end
