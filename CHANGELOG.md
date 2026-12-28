# Changelog

All notable changes to Flux FTP. Versions follow [semantic versioning](https://semver.org); releases are tagged
`v<version>` on GitHub.

## [0.2.0]

### New

- **Folders are merged.** Sending a folder over one of the same name adds new files, replaces changed ones and leaves
  everything else alone. Before anything is replaced you see how many files are new, changed and identical, and decide
  for all of them or file by file.
- **SFTP**, with passwords, key files, SSH agents and Pageant.
- **Tabs**: several servers at once, each with its own folders.
- **A server list** with folders, colors, notes and bookmarks, and an import from FileZilla.
- **Folder trees**, comparison of the two sides, and browsing both in step.
- **Editing on the server**: a saved file is offered for upload.
- **Search** on the server and on the computer, and filters for what is neither shown nor sent.
- **The queue** can be paused, reordered and limited in speed, survives a restart, and can turn the computer off at the
  end.
- **Permissions** for whole folders, SOCKS5 and HTTP proxies, active mode, and commands of your own in the log.
- **Nine languages**, in the program and in its installer.

### Better

- A replaced file is uploaded under a temporary name first: the old one stays until the new one has arrived whole.
- The speed is an average over three seconds and no longer jumps with servers that take data in bursts.

### Fixed

- A folder sent over an existing one asked to replace it as a whole.

## [0.1.0]

- The first version: FTP and FTPS, a transfer queue, and motion that shows where files are going.
