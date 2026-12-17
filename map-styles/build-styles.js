// sbrava map themes. One builder, two targets:
//  mode "page": inline GeoJSON (source "osm", property l/c/h) used by the proposals page
//  mode "omt":  OpenMapTiles vector schema (OpenFreeMap) used by MapLibre Native on iOS
var SB_THEMES = {
  toon: {
    name: "Toon Night", pitch: 52, bearing: -28,
    bg: "#121411", park: "#22301B", grass: "#1D2917", wood: "#1A2814", pitch_: "#2B3B22",
    water: "#0E3236", waterEdge: "#2B6F73",
    bldg: "#3A3E35", bldgSide: "#1A1C18", bldgLine: "#050605", extrude: true, bldgOpacity: 1,
    major: "#666B5D", minor: "#4B5044", path: "#5E7346", casing: "#050605", casingW: 2.2,
    rail: "#2F332C", cap: "round", join: "round",
    label: "#C9CCC2", halo: "#121411",
    route: "#C6F432", routeCase: "#050605", routeW: 7, routeGlow: null, routeDash: null,
    light: { color: "#ffffff", intensity: 0.55, position: [1.4, 210, 50] }
  },
  ghibli: {
    name: "Ghibli Day", pitch: 38, bearing: -12,
    bg: "#E6ECCB", park: "#B6D88A", grass: "#C7E3A1", wood: "#8DBE6C", pitch_: "#D3EAA9",
    water: "#A8D4EA", waterEdge: "#78B3D4",
    bldg: "#F3DCC6", bldgSide: "#E4C2A6", bldgLine: null, extrude: true, bldgOpacity: 0.92,
    major: "#FFF4D8", minor: "#FFF8E8", path: "#F7EFD2", casing: "#FFFFFF", casingW: 2.6,
    shadow: "#CFC6A3",
    rail: "#C9BFA0", cap: "round", join: "round",
    label: "#5C6B4A", halo: "#F5F7E6",
    route: "#E8553A", routeCase: "#FFFFFF", routeW: 7, routeGlow: null, routeDash: null,
    light: { color: "#fff1d6", intensity: 0.35, position: [1.3, 160, 40] }
  },
  pixel: {
    name: "Pixel Quest", pitch: 0, bearing: 0,
    bg: "#7BBF4E", park: "#3E8E3A", grass: "#5BAA45", wood: "#2E7231", pitch_: "#9AD35A",
    water: "#3A7BD5", waterEdge: "#A6DBFF",
    bldg: "#C9573F", bldgSide: "#8E3426", bldgLine: "#1C1A2E", extrude: false, bldgOpacity: 1,
    major: "#E2C27E", minor: "#D6B26C", path: "#C79E5C", casing: "#5A3B22", casingW: 2,
    rail: "#5A5A6E", cap: "butt", join: "miter",
    label: "#FFFFFF", halo: "#1C1A2E",
    route: "#FFD23F", routeCase: "#1C1A2E", routeW: 6, routeGlow: null, routeDash: [1.4, 1],
    pattern: true,
    light: { color: "#ffffff", intensity: 0.2, position: [1.2, 90, 80] }
  },
  neon: {
    name: "Cel Arcade", pitch: 58, bearing: 34,
    bg: "#170D2B", park: "#22123E", grass: "#1F1138", wood: "#24134A", pitch_: "#2A1752",
    water: "#0A1A3E", waterEdge: "#2DE2E6",
    bldg: "#2A1850", bldgSide: "#1B0F36", bldgLine: "#FF3EA5", extrude: true, bldgOpacity: 0.95,
    major: "#FF3EA5", minor: "#2DE2E6", path: "#6E52A8", casing: null, casingW: 0,
    glow: true,
    rail: "#5B3F8F", cap: "round", join: "round",
    label: "#F4E9FF", halo: "#170D2B",
    route: "#C6F432", routeCase: "#170D2B", routeW: 6, routeGlow: "#C6F432", routeDash: null,
    light: { color: "#b18cff", intensity: 0.6, position: [1.5, 60, 60] }
  }
};

function sbBuildStyle(id, mode, data) {
  var t = SB_THEMES[id];
  var omt = mode === "omt";
  var S = omt ? "openmaptiles" : "osm";
  function L(o) { return o; }
  // filters per feature class
  var f = omt ? {
    water: null, park: null,
    grass: ["in", ["get", "class"], ["literal", ["grass", "farmland"]]],
    wood: ["==", ["get", "class"], "wood"],
    pitch: ["in", ["get", "class"], ["literal", ["pitch", "stadium", "playground"]]],
    major: ["in", ["get", "class"], ["literal", ["motorway", "trunk", "primary", "secondary", "tertiary"]]],
    minor: ["in", ["get", "class"], ["literal", ["minor", "service"]]],
    path: ["==", ["get", "class"], "path"],
    rail: ["in", ["get", "class"], ["literal", ["rail", "transit"]]]
  } : {
    water: ["==", ["get", "l"], "water"], park: ["==", ["get", "l"], "park"],
    grass: ["==", ["get", "l"], "grass"], wood: ["==", ["get", "l"], "wood"],
    pitch: ["==", ["get", "l"], "pitch"],
    major: ["all", ["==", ["get", "l"], "road"], ["==", ["get", "c"], "major"]],
    minor: ["all", ["==", ["get", "l"], "road"], ["==", ["get", "c"], "minor"]],
    path: ["all", ["==", ["get", "l"], "road"], ["==", ["get", "c"], "path"]],
    rail: ["==", ["get", "l"], "rail"]
  };
  var bf = omt ? null : ["==", ["get", "l"], "building"];
  function src(layer, sl, filter) {
    if (omt) { layer["source-layer"] = sl; }
    layer.source = S;
    if (filter) layer.filter = filter;
    return layer;
  }
  var z = function (a, b) { return ["interpolate", ["exponential", 1.5], ["zoom"], 12, a, 18, b]; };
  var lay = { "line-cap": t.cap, "line-join": t.join };
  var layers = [];
  layers.push({ id: "bg", type: "background", paint: { "background-color": t.bg } });
  layers.push(src({ id: "park", type: "fill", paint: { "fill-color": t.park } }, "park", f.park));
  if (t.pattern) layers.push(src({ id: "park-pattern", type: "fill", paint: { "fill-pattern": "sb-trees" } }, "park", f.park));
  layers.push(src({ id: "grass", type: "fill", paint: { "fill-color": t.grass } }, "landcover", f.grass));
  layers.push(src({ id: "wood", type: "fill", paint: { "fill-color": t.wood } }, "landcover", f.wood));
  if (t.pattern) layers.push(src({ id: "wood-pattern", type: "fill", paint: { "fill-pattern": "sb-trees" } }, "landcover", f.wood));
  layers.push(src({ id: "pitch", type: "fill", paint: { "fill-color": t.pitch_ } }, "landuse", f.pitch));
  layers.push(src({ id: "water", type: "fill", paint: { "fill-color": t.water } }, "water", f.water));
  layers.push(src({ id: "water-edge", type: "line", layout: lay, paint: { "line-color": t.waterEdge, "line-width": z(1, 3) } }, "water", f.water));
  layers.push(src({ id: "rail", type: "line", layout: lay, paint: { "line-color": t.rail, "line-width": z(0.6, 2), "line-dasharray": [3, 2] } }, "transportation", f.rail));
  // roads: shadow (ghibli), casing (ink), glow (neon), fill
  var RW = { path: [0.8, 3.2], minor: [1.2, 9], major: [2.2, 16] };
  var rw = {}; Object.keys(RW).forEach(function (k) { rw[k] = z(RW[k][0], RW[k][1]); });
  var zm = function (k, fn) { return z(fn(RW[k][0]), fn(RW[k][1])); };
  ["path", "minor", "major"].forEach(function (k) {
    if (t.shadow) layers.push(src({ id: k + "-shadow", type: "line", layout: lay, paint: { "line-color": t.shadow, "line-width": rw[k], "line-gap-width": 0, "line-translate": [1.5, 2.5], "line-blur": 2, "line-opacity": 0.55 } }, "transportation", f[k]));
    if (t.casing) layers.push(src({ id: k + "-casing", type: "line", layout: lay, paint: { "line-color": t.casing, "line-width": rw[k], "line-gap-width": 0, "line-offset": 0 } }, "transportation", f[k]));
    if (t.glow && k !== "path") layers.push(src({ id: k + "-glow", type: "line", layout: lay, paint: { "line-color": t[k], "line-width": zm(k, function (v) { return v * 3; }), "line-blur": zm(k, function (v) { return v * 2.2; }), "line-opacity": 0.35 } }, "transportation", f[k]));
  });
  ["path", "minor", "major"].forEach(function (k) {
    var p = { "line-color": t[k], "line-width": t.casing ? zm(k, function (v) { return Math.max(0.4, v - t.casingW); }) : (t.glow ? zm(k, function (v) { return v * 0.45; }) : rw[k]) };
    if (k === "path" && !t.glow) p["line-dasharray"] = t.pattern ? [1, 1] : [2, 1.5];
    layers.push(src({ id: k, type: "line", layout: lay, paint: p }, "transportation", f[k]));
  });
  // buildings
  if (t.extrude) {
    layers.push(src({ id: "building-3d", type: "fill-extrusion", minzoom: 14, paint: {
      "fill-extrusion-color": t.bldg,
      "fill-extrusion-height": omt ? ["coalesce", ["get", "render_height"], 10] : ["get", "h"],
      "fill-extrusion-base": 0,
      "fill-extrusion-opacity": t.bldgOpacity,
      "fill-extrusion-vertical-gradient": false
    } }, "building", bf));
  } else {
    layers.push(src({ id: "building-shadow", type: "fill", paint: { "fill-color": t.bldgSide, "fill-translate": [2, 3] } }, "building", bf));
    layers.push(src({ id: "building", type: "fill", paint: { "fill-color": t.bldg } }, "building", bf));
  }
  if (t.bldgLine) layers.push(src({ id: "building-ink", type: "line", minzoom: 15, layout: { "line-join": t.join }, paint: { "line-color": t.bldgLine, "line-width": t.glow ? 0.8 : 1.1, "line-opacity": t.glow ? 0.7 : 1 } }, "building", bf));
  // route (filled at runtime by the app; inline on the page)
  var routeData = (data && data.route) || { type: "FeatureCollection", features: [] };
  var rlay = { "line-cap": t.routeDash ? "butt" : "round", "line-join": t.join };
  if (t.routeGlow) layers.push({ id: "route-glow", type: "line", source: "route", layout: rlay, paint: { "line-color": t.routeGlow, "line-width": t.routeW * 3.2, "line-blur": t.routeW * 2.4, "line-opacity": 0.55 } });
  layers.push({ id: "route-casing", type: "line", source: "route", layout: rlay, paint: { "line-color": t.routeCase, "line-width": t.routeW + 5 } });
  var rp = { "line-color": t.route, "line-width": t.routeW };
  if (t.routeDash) rp["line-dasharray"] = t.routeDash;
  layers.push({ id: "route", type: "line", source: "route", layout: rlay, paint: rp });
  // labels only where glyphs can load (native app)
  if (omt) {
    var txt = { "text-color": t.label, "text-halo-color": t.halo, "text-halo-width": 1.6 };
    layers.push({ id: "label-road", type: "symbol", source: S, "source-layer": "transportation_name", minzoom: 15, filter: f.major,
      layout: { "symbol-placement": "line", "text-field": ["get", "name"], "text-font": ["Noto Sans Bold"], "text-size": 12, "text-letter-spacing": 0.02 }, paint: txt });
    layers.push({ id: "label-park", type: "symbol", source: S, "source-layer": "park", minzoom: 14,
      layout: { "text-field": ["get", "name"], "text-font": ["Noto Sans Italic"], "text-size": 13 }, paint: txt });
    layers.push({ id: "label-place", type: "symbol", source: S, "source-layer": "place", maxzoom: 16, filter: ["in", ["get", "class"], ["literal", ["suburb", "neighbourhood", "quarter"]]],
      layout: { "text-field": ["get", "name"], "text-font": ["Noto Sans Bold"], "text-size": 13, "text-transform": "uppercase", "text-letter-spacing": 0.08 }, paint: txt });
  }
  var style = {
    version: 8,
    name: "sbrava " + t.name,
    metadata: { "sbrava:id": id, "sbrava:sprites": t.pattern ? ["sb-trees (16x16, add at runtime)"] : [] },
    light: { anchor: "viewport", color: t.light.color, intensity: t.light.intensity, position: t.light.position },
    sources: {},
    layers: layers
  };
  if (omt) {
    style.sources.openmaptiles = { type: "vector", url: "https://tiles.openfreemap.org/planet",
      attribution: "OpenFreeMap © OpenMapTiles · Data © OpenStreetMap contributors" };
    style.glyphs = "https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf";
  } else {
    style.sources.osm = { type: "geojson", data: data.osm, attribution: "© OpenStreetMap contributors" };
  }
  style.sources.route = { type: "geojson", data: routeData };
  return style;
}
if (typeof module !== "undefined") module.exports = { SB_THEMES: SB_THEMES, sbBuildStyle: sbBuildStyle };
