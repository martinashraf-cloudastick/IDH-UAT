Id johnId = [SELECT Id FROM User WHERE Username = 'johnnaguib8@gmail.com.devm' LIMIT 1].Id;
VisitMonthlyPlanningService.setReferenceDateForTest(Date.newInstance(2026, 9, 6));
VisitMonthlyPlanningService.PlanningDataResult r = VisitMonthlyPlanningService.loadPlanningData(johnId);
System.debug('accounts=' + r.accounts.size() + ' planId=' + r.planId);
