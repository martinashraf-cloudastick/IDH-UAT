Set<String> keys = new Set<String>{ 'MAGOSORT01Dr Lead', 'MAGOSORT02Dr Lead' };
Map<String, VisitPlanMagoService.BrandRevenueTotals> totals = VisitPlanMagoService.aggregateByExtIdRegion(
  keys,
  2026,
  8
);
System.debug('totals size=' + totals.size());
