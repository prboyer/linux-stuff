# PiHole Deployment Notes

2026-10-18: systemd-resolved stub resolver needed to be disabled because of a known conflict that prevents PiHole from binding to 53/tcp. See [the PiHole knowlegebase](https://docs.pi-hole.net/docker/tips-and-tricks/) for more information.
```bash
sudo sh -c 'mkdir -p /etc/systemd/resolved.conf.d && printf "[Resolve]\nDNSStubListener=no\n" | tee /etc/systemd/resolved.conf.d/no-stub.conf';
sudo systemctl restart systemd-resolved
```
