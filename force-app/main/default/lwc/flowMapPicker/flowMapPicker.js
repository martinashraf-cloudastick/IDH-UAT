import { LightningElement, api, track, wire } from 'lwc';
import { loadScript, loadStyle } from 'lightning/platformResourceLoader';
import { FlowAttributeChangeEvent } from 'lightning/flowSupport';
import getMapboxToken from '@salesforce/apex/mrmMapConfigController.getMapboxToken';
import LEAFLET_JS  from '@salesforce/resourceUrl/leafletJS';
import LEAFLET_CSS from '@salesforce/resourceUrl/leafletCSS';

const NOMINATIM    = 'https://nominatim.openstreetmap.org';
const MAPBOX_STYLE = 'mapbox/streets-v12';
const DEFAULT_LAT  = 30.0444;   // Cairo
const DEFAULT_LNG  = 31.2357;
const DEFAULT_ZOOM = 12;
const DEBOUNCE_MS  = 400;

// Self-contained SVG pin — no external images, no broken icon issues
const PIN_ICON_HTML = `
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 48" width="32" height="48">
        <path fill="#E74C3C" stroke="#C0392B" stroke-width="1.5"
              d="M16 0C7.2 0 0 7.2 0 16c0 10.8 16 32 16 32S32 26.8 32 16C32 7.2 24.8 0 16 0z"/>
        <circle fill="white" cx="16" cy="16" r="7"/>
        <circle fill="#E74C3C" cx="16" cy="16" r="4"/>
    </svg>`;

export default class FlowMapPicker extends LightningElement {
    // ── Flow output properties ──────────────────────────────────────────────
    @api latitude  = '';
    @api longitude = '';
    @api address   = '';
    @api area      = '';
    @api city      = '';
    @api accuracy  = '';

    // ── Internal state ──────────────────────────────────────────────────────
    @track searchQuery    = '';
    @track suggestions    = [];
    @track isLoading      = false;
    @track loadingMessage = 'Loading map…';
    @track errorMessage   = '';

    _map             = null;
    _marker          = null;
    _accuracyCircle  = null;
    _mapboxToken     = null;
    _leafletReady    = false;
    _mapInitialized  = false;
    _debounceTimer   = null;

    // ── Wire: fetch Mapbox token from Custom Metadata ───────────────────────
    @wire(getMapboxToken)
    wiredToken({ data, error }) {
        if (data) {
            this._mapboxToken = data;
            this._tryInitMap();
        } else if (error) {
            this.isLoading    = false;
            this.errorMessage = error.body ? error.body.message : 'Failed to load map token.';
        }
    }

    // ── Lifecycle ───────────────────────────────────────────────────────────
    connectedCallback() {
        this.isLoading      = true;
        this.loadingMessage = 'Loading map library…';

        Promise.all([
            loadScript(this, LEAFLET_JS),
            loadStyle(this, LEAFLET_CSS)
        ])
        .then(() => {
            this._leafletReady = true;
            this._tryInitMap();
        })
        .catch(err => {
            this.isLoading    = false;
            this.errorMessage = 'Failed to load map library: ' + (err.message || err);
        });
    }

    renderedCallback() {
        this._tryInitMap();
    }

    disconnectedCallback() {
        if (this._map) {
            this._map.remove();
            this._map = null;
        }
        clearTimeout(this._debounceTimer);
    }

    // ── Map initialisation ──────────────────────────────────────────────────
    _tryInitMap() {
        if (!this._leafletReady || !this._mapboxToken || this._mapInitialized) return;

        const container = this.refs.mapEl;
        if (!container) return;

        this._mapInitialized = true;

        // eslint-disable-next-line no-undef
        const L = window.L;

        this._map = L.map(container, { zoomControl: true })
            .setView([DEFAULT_LAT, DEFAULT_LNG], DEFAULT_ZOOM);

        L.tileLayer(
            `https://api.mapbox.com/styles/v1/${MAPBOX_STYLE}/tiles/{z}/{x}/{y}?access_token=${this._mapboxToken}`,
            {
                tileSize    : 512,
                zoomOffset  : -1,
                maxZoom     : 22,
                attribution :
                    '© <a href="https://www.mapbox.com/about/maps/">Mapbox</a> ' +
                    '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>'
            }
        ).addTo(this._map);

        this._map.on('click', e => {
            this._placeMarker(e.latlng.lat, e.latlng.lng);
            this._reverseGeocode(e.latlng.lat, e.latlng.lng, null);
        });

        this.isLoading = false;
    }

    // ── Marker (SVG divIcon — no broken image issues) ───────────────────────
    _buildIcon() {
        // eslint-disable-next-line no-undef
        return window.L.divIcon({
            html        : PIN_ICON_HTML,
            className   : '',           // no default leaflet-div-icon border/bg
            iconSize    : [32, 48],
            iconAnchor  : [16, 48],     // tip of pin touches the coordinate
            popupAnchor : [0, -50]
        });
    }

    _placeMarker(lat, lng) {
        // eslint-disable-next-line no-undef
        const L = window.L;

        if (this._marker)        { this._map.removeLayer(this._marker); }
        if (this._accuracyCircle){ this._map.removeLayer(this._accuracyCircle); this._accuracyCircle = null; }

        this._marker = L.marker([lat, lng], {
            icon     : this._buildIcon(),
            draggable: true
        }).addTo(this._map);

        this._marker.on('dragend', e => {
            const pos = e.target.getLatLng();
            this._reverseGeocode(pos.lat, pos.lng, null);
        });
    }

    _drawAccuracyCircle(lat, lng, meters) {
        // eslint-disable-next-line no-undef
        const L = window.L;
        if (this._accuracyCircle) { this._map.removeLayer(this._accuracyCircle); }
        this._accuracyCircle = L.circle([lat, lng], {
            radius      : meters,
            color       : '#2196F3',
            fillColor   : '#2196F3',
            fillOpacity : 0.12,
            weight      : 1
        }).addTo(this._map);
    }

    // ── Geolocation ─────────────────────────────────────────────────────────
    handleDetectLocation() {
        if (!navigator.geolocation) {
            this.errorMessage = 'Geolocation is not supported by this browser.';
            return;
        }
        this.isLoading      = true;
        this.loadingMessage = 'Detecting your location…';

        navigator.geolocation.getCurrentPosition(
            pos => {
                const { latitude: lat, longitude: lng, accuracy: acc } = pos.coords;
                this._map.setView([lat, lng], 17);
                this._placeMarker(lat, lng);
                this._drawAccuracyCircle(lat, lng, acc);
                this._reverseGeocode(lat, lng, acc);
            },
            err => {
                this.isLoading    = false;
                this.errorMessage = 'Location error: ' + err.message;
            },
            { enableHighAccuracy: true, timeout: 15000, maximumAge: 0 }
        );
    }

    // ── Search ──────────────────────────────────────────────────────────────
    handleSearchInput(event) {
        this.searchQuery = event.target.value;
        clearTimeout(this._debounceTimer);
        if (this.searchQuery.trim().length < 3) { this.suggestions = []; return; }
        this._debounceTimer = setTimeout(
            () => this._fetchSuggestions(this.searchQuery.trim()),
            DEBOUNCE_MS
        );
    }

    handleSearchKeyup(event) {
        if (event.key === 'Enter') {
            clearTimeout(this._debounceTimer);
            this.suggestions = [];
            this._searchLocation(this.searchQuery.trim());
        }
    }

    handleSearch() {
        clearTimeout(this._debounceTimer);
        this.suggestions = [];
        this._searchLocation(this.searchQuery.trim());
    }

    handleSuggestionClick(event) {
        const id  = event.currentTarget.dataset.id;
        const hit = this.suggestions.find(s => String(s.place_id) === String(id));
        if (!hit) return;
        this.searchQuery = hit.display_name;
        this.suggestions = [];
        const lat = parseFloat(hit.lat);
        const lng = parseFloat(hit.lon);
        this._map.setView([lat, lng], 16);
        this._placeMarker(lat, lng);
        this._processAddress(hit.address, lat, lng, null, hit.display_name);
    }

    _fetchSuggestions(query) {
        fetch(
            `${NOMINATIM}/search?format=json&q=${encodeURIComponent(query)}&limit=5&addressdetails=1&accept-language=en`,
            { headers: { 'User-Agent': 'SalesforceFlowMapPicker/1.0' } }
        )
        .then(r => r.json())
        .then(data => { this.suggestions = Array.isArray(data) ? data : []; })
        .catch(() => { this.suggestions = []; });
    }

    _searchLocation(query) {
        if (!query) return;
        this.isLoading      = true;
        this.loadingMessage = 'Searching…';

        fetch(
            `${NOMINATIM}/search?format=json&q=${encodeURIComponent(query)}&limit=1&addressdetails=1&accept-language=en`,
            { headers: { 'User-Agent': 'SalesforceFlowMapPicker/1.0' } }
        )
        .then(r => r.json())
        .then(data => {
            this.isLoading = false;
            if (!data || data.length === 0) {
                this.errorMessage = `No results found for "${query}".`;
                return;
            }
            const hit = data[0];
            const lat = parseFloat(hit.lat);
            const lng = parseFloat(hit.lon);
            this._map.setView([lat, lng], 16);
            this._placeMarker(lat, lng);
            this._processAddress(hit.address, lat, lng, null, hit.display_name);
        })
        .catch(err => {
            this.isLoading    = false;
            this.errorMessage = 'Search failed: ' + (err.message || err);
        });
    }

    // ── Reverse geocoding ───────────────────────────────────────────────────
    _reverseGeocode(lat, lng, accuracyMeters) {
        this.isLoading      = true;
        this.loadingMessage = 'Fetching address…';

        fetch(
            `${NOMINATIM}/reverse?format=json&lat=${lat}&lon=${lng}&addressdetails=1&accept-language=en`,
            { headers: { 'User-Agent': 'SalesforceFlowMapPicker/1.0' } }
        )
        .then(r => r.json())
        .then(data => {
            this.isLoading = false;
            if (data && data.address) {
                this._processAddress(data.address, lat, lng, accuracyMeters, data.display_name);
            } else {
                this._commitOutputs(lat.toFixed(6), lng.toFixed(6), '', '', '',
                    accuracyMeters != null ? String(Math.round(accuracyMeters)) : '');
            }
        })
        .catch(() => {
            this.isLoading = false;
            this._commitOutputs(lat.toFixed(6), lng.toFixed(6), '', '', '',
                accuracyMeters != null ? String(Math.round(accuracyMeters)) : '');
        });
    }

    // ── Address parsing ─────────────────────────────────────────────────────
    _processAddress(addrObj, lat, lng, accuracyMeters, displayName) {
        const city = addrObj.city || addrObj.town || addrObj.village ||
                     addrObj.municipality || addrObj.county || '';
        const area = addrObj.suburb || addrObj.neighbourhood || addrObj.quarter ||
                     addrObj.district || addrObj.state_district || '';
        const accStr = accuracyMeters != null
            ? String(Math.round(accuracyMeters)) : '';

        if (this._marker) {
            this._marker
                .bindPopup(`<b>${city || area}</b><br><small>${displayName || ''}</small>`)
                .openPopup();
        }

        this._commitOutputs(lat.toFixed(6), lng.toFixed(6),
            displayName || '', area, city, accStr);
    }

    // ── Flow outputs ────────────────────────────────────────────────────────
    _commitOutputs(lat, lng, addr, area, city, acc) {
        this.latitude  = lat;
        this.longitude = lng;
        this.address   = addr;
        this.area      = area;
        this.city      = city;
        this.accuracy  = acc;

        this.dispatchEvent(new FlowAttributeChangeEvent('latitude',  lat));
        this.dispatchEvent(new FlowAttributeChangeEvent('longitude', lng));
        this.dispatchEvent(new FlowAttributeChangeEvent('address',   addr));
        this.dispatchEvent(new FlowAttributeChangeEvent('area',      area));
        this.dispatchEvent(new FlowAttributeChangeEvent('city',      city));
        this.dispatchEvent(new FlowAttributeChangeEvent('accuracy',  acc));
    }

    // ── UI helpers ──────────────────────────────────────────────────────────
    clearError()    { this.errorMessage = ''; }

    clearLocation() {
        if (this._marker)       { this._map.removeLayer(this._marker);       this._marker = null; }
        if (this._accuracyCircle){ this._map.removeLayer(this._accuracyCircle); this._accuracyCircle = null; }
        this._commitOutputs('', '', '', '', '', '');
    }

    get hasLocation()    { return !!(this.latitude && this.longitude); }
    get showHint()       { return !this.hasLocation && !this.isLoading; }
    get showSuggestions(){ return this.suggestions && this.suggestions.length > 0; }
}