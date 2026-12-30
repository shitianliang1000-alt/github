# An album of the photos in a folder: put your own there.

needs files.read "photos"

photos = filter(list_files("photos"), file => ends_with(lower(file), ".jpg"))

window "Album" {
  color("teal")
  photo = select("Photo", photos)
  image("photos/{photo}")
  row {
    for other in photos { image("photos/{other}") }
  }
}
