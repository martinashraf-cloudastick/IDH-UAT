List<User> reps = [
  SELECT Id, Name, Username
  FROM User
  WHERE Name LIKE '%Sliem%'
  LIMIT 5
];
for (User u : reps) {
  System.debug('USER ' + u.Id + ' ' + u.Name);
}
