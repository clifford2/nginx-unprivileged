# Nginx Container Image

## About

This code builds a container image that runs the community version of
[NGINX](https://nginx.org/) as a non root, unprivileged user.

Notable differences with respect to the official NGINX Docker image include:

- The default NGINX listen port is `8080` instead of `80`.
- The default NGINX user directive in `/etc/nginx/nginx.conf` has been removed.
- The default NGINX PID has been moved from `/var/run/nginx.pid` to `/tmp/nginx.pid`.
- Change `*_temp_path` variables to `/tmp/*`.

It is based on the same idea as the official version:
[`docker.io/nginx/nginx-unprivileged`](https://hub.docker.com/r/nginx/nginx-unprivileged).

## License & Disclaimer

NGINX is licensed under the [BSD 2-Clause License](LICENSES/BSD-2-Clause.txt).

My additions are shared under the MIT No Attribution License.
It is provided *AS IS*, without warranty of any kind.
See [`LICENSES/MIT-0.txt`](LICENSES/MIT-0.txt) for the full license text and disclaimer.

## Security

This code is updated as often as possible, and support is provided on a
best effort basis only.

Please report any problems or vulnerabilities by opening a
[GitHub issue here](https://github.com/clifford2/nginx-unprivileged/issues).
