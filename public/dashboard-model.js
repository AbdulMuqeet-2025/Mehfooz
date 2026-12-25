(function (root, factory) {
  const model = factory();
  if (typeof module === 'object' && module.exports) module.exports = model;
  else root.MehfoozDashboard = model;
}(typeof globalThis === 'object' ? globalThis : this, function () {
  function requestsForProvider(requests, provider = '') {
    return requests.filter(request => !provider || request.offeredProvider === provider || request.provider === provider);
  }

  function pendingOffersForRequest(state, requestId) {
    const ambulances = new Map((state.fleet || []).map(ambulance => [ambulance.id, ambulance]));
    return (state.offers || [])
      .filter(offer => offer.requestId === requestId && ['PENDING', 'QUEUED'].includes(offer.status))
      .sort((a, b) => a.position - b.position)
      .map(offer => ({ ...offer, ambulance: ambulances.get(offer.ambulanceId) || null }));
  }

  function adminSummary(state) {
    const busyStatuses = ['OFFERED', 'DISPATCHED', 'EN_ROUTE', 'ARRIVED', 'PATIENT_ONBOARD', 'RETURNING'];
    const activeStatuses = ['SEARCHING', 'ESCALATED', 'CONFIRMED', 'EN_ROUTE', 'ARRIVED', 'PATIENT_ONBOARD'];
    const confirmedStatuses = ['CONFIRMED', 'EN_ROUTE', 'ARRIVED', 'PATIENT_ONBOARD'];
    const waitingStatuses = ['SEARCHING', 'ESCALATED'];
    const countRequests = statuses => state.requests.filter(request => statuses.includes(request.status)).length;
    const providerCount = new Set(state.fleet.map(ambulance => ambulance.provider)).size;

    return [
      [state.fleet.length, 'Demo ambulances'],
      [state.fleet.filter(ambulance => ambulance.status === 'AVAILABLE').length, 'Available'],
      [state.fleet.filter(ambulance => busyStatuses.includes(ambulance.status)).length, 'Busy / offered'],
      [state.fleet.filter(ambulance => ambulance.status === 'OUT_OF_SERVICE').length, 'Out of service'],
      [countRequests(activeStatuses), 'Active requests'],
      [countRequests(confirmedStatuses), 'Confirmed dispatches'],
      [countRequests(waitingStatuses), 'Awaiting provider'],
      [providerCount, 'Demo providers'],
      [countRequests(['ESCALATED']), 'Escalated'],
      [countRequests(['COMPLETED']), 'Completed'],
    ];
  }

  function displayedEta(request, calculatedMinutes) {
    const dispatcherEta = Number(request?.eta);
    return Number.isInteger(dispatcherEta) && dispatcherEta > 0 ? dispatcherEta : calculatedMinutes;
  }

  function filterFleet(fleet, filters = {}) {
    return (fleet || []).filter(ambulance =>
      (!filters.provider || ambulance.provider === filters.provider) &&
      (!filters.status || filters.status === 'ALL' || ambulance.status === filters.status) &&
      (!filters.type || ambulance.type === filters.type) &&
      (!filters.capability || (ambulance.capabilities || '').toLowerCase().includes(filters.capability.toLowerCase()))
    );
  }

  function pendingDispatchMessage(request) {
    if (request.status === 'NO_PROVIDER_AVAILABLE') {
      return 'No suitable demo provider is currently available. Contact official emergency services for real emergencies.';
    }
    if (request.offeredProvider) {
      return `Offer sent to ${request.offeredProvider}; waiting for provider acceptance. No dispatch is confirmed yet.`;
    }
    return 'Searching for an available matching demo ambulance. No dispatch is confirmed yet.';
  }

  return { requestsForProvider, pendingOffersForRequest, adminSummary, displayedEta, pendingDispatchMessage, filterFleet };
}));
