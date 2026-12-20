# First login on the console: create the user account, then root is locked.
if [ -e /etc/cloudkey-setup ] && [ "$(id -u)" = 0 ] && [ -t 0 ] && [ -x /usr/local/sbin/cloudkey-setup ]; then
	/usr/local/sbin/cloudkey-setup
fi
