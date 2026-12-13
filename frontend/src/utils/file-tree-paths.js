function collectDirectories(paths) {
  const directories = new Set()
  for (const path of paths) {
    let separator = path.lastIndexOf('/')
    while (separator >= 0) {
      const directory = path.slice(0, separator)
      if (directories.has(directory)) break
      directories.add(directory)
      separator = directory.lastIndexOf('/')
    }
  }
  return directories
}

/** Maps repository paths to rows. Pierre shows the Git status for each row. */
export function fileTreePaths(files) {
  const paths = new Map(files.map(({ path }) => [path, path]))
  const deleted = files.filter((file) => file.status === 'deleted')
  if (deleted.length === 0) return paths

  const currentFiles = new Set(files.filter((file) => file.status !== 'deleted').map(({ path }) => path))
  const currentDirectories = collectDirectories(currentFiles)
  const occupied = collectDirectories(paths.keys())
  for (const path of paths.keys()) occupied.add(path)

  for (const { path } of deleted) {
    let directoryEnd = path.lastIndexOf('/') + 1
    let conflicts = currentDirectories.has(path)

    for (let end = path.indexOf('/'); end >= 0; end = path.indexOf('/', end + 1)) {
      if (currentFiles.has(path.slice(0, end))) {
        directoryEnd = path.lastIndexOf('/', end - 1) + 1
        conflicts = true
        break
      }
    }
    if (!conflicts) continue

    const directory = path.slice(0, directoryEnd)
    const name = path.slice(directoryEnd).split('/').join(' › ')
    // Pierre requires distinct paths for files and folders.
    const label = `${directory}${name}`
    let rowPath = label
    for (let number = 1; occupied.has(rowPath); number++) {
      const suffix = number === 1 ? 'file' : `file ${number}`
      rowPath = `${label} (${suffix})`
    }
    occupied.add(rowPath)
    paths.set(path, rowPath)
  }
  return paths
}
