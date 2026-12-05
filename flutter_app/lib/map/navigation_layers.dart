/// Capas propias sobre el estilo base, en el mismo orden que en Android.
List<Map<String, dynamic>> ownLayers(String routeCasing, String badgeRing) => [
  {
    'id': 'route-shadow',
    'type': 'line',
    'source': 'route',
    'layout': {'line-cap': 'round', 'line-join': 'round'},
    'paint': {
      'line-color': routeCasing,
      'line-width': 21,
      'line-opacity': 0.22,
      'line-blur': 6,
    },
  },
  {
    'id': 'route-casing',
    'type': 'line',
    'source': 'route',
    'layout': {'line-cap': 'round', 'line-join': 'round'},
    'paint': {'line-color': routeCasing, 'line-width': 15},
  },
  {
    'id': 'route-fill',
    'type': 'line',
    'source': 'route',
    'layout': {'line-cap': 'round', 'line-join': 'round'},
    'paint': {'line-color': '#34796C', 'line-width': 8},
  },
  {
    'id': 'roadbook-halo',
    'type': 'circle',
    'source': 'notes',
    'paint': {
      'circle-color': routeCasing,
      'circle-radius': ['get', 'halo'],
      'circle-opacity': 0.25,
      'circle-blur': 1,
    },
  },
  {
    'id': 'roadbook-badges',
    'type': 'circle',
    'source': 'notes',
    'paint': {
      'circle-color': ['get', 'color'],
      'circle-radius': ['get', 'radius'],
      'circle-stroke-color': badgeRing,
      'circle-stroke-width': 2.5,
    },
  },
  {
    'id': 'roadbook-labels',
    'type': 'symbol',
    'source': 'notes',
    'layout': {
      'text-field': ['get', 'label'],
      'text-font': ['Noto Sans Bold'],
      'text-size': 11,
      'text-allow-overlap': true,
      'text-ignore-placement': true,
    },
    'paint': {'text-color': '#FFFFFF'},
  },
  {
    'id': 'vehicle-icon',
    'type': 'symbol',
    'source': 'vehicle',
    'layout': {
      'icon-image': 'rally-car',
      'icon-size': 1,
      'icon-rotate': ['get', 'heading'],
      'icon-allow-overlap': true,
      'icon-ignore-placement': true,
      'icon-rotation-alignment': 'map',
    },
  },
];
