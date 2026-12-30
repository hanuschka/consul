export default class AddressTableProvider {
  constructor(url) {
    this.url = url
    this.options = { params: {} }
  }

  async search({ query }) {
    const separator = this.url.includes("?") ? "&" : "?"
    const response = await fetch(`${this.url}${separator}query=${encodeURIComponent(query)}`, {
      credentials: "same-origin",
      headers: { Accept: "application/json" }
    })
    if (!response.ok) return []

    const items = await response.json()

    return items.map((item) => ({ x: item.lng, y: item.lat, label: item.label, bounds: null, raw: item }))
  }
}
