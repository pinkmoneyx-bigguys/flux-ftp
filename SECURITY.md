# Security policy

## Reporting a vulnerability

Please **do not** report security problems in public issues. Use GitHub's
[private vulnerability reporting](https://github.com/pinkmoneyx-bigguys/flux-ftp/security/advisories/new) instead.

It helps to include:

1. what kind of problem it is and which part of Flux FTP it affects (the interface, a protocol, the installer…);
2. the steps to reproduce it;
3. a proof of concept, if you have one;
4. what an attacker could do with it.

You will get an answer as soon as possible, and credit in the release notes if you would like it.

## Supported versions

Only the latest release gets security fixes.

## What Flux FTP promises

- Passwords are kept in the Windows Credential Manager, never in the server list, the queue or the log.
- An unknown certificate or host key is shown before anything is sent, and a changed one is never accepted silently.
- A password goes over an unencrypted connection only after you have agreed to it for that server.
- An update comes from this repository's releases over HTTPS and is installed only if its SHA-256 matches the one GitHub
  lists. The check for updates sends nothing about you or your servers.
- Names sent by a server cannot place a file outside the folder you download to.

Anything that breaks one of these is a vulnerability.
