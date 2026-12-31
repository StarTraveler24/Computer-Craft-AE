ServerEvents.recipes(event => {
  // Refine Petrochem kerosene into the fluid accepted by AeroEngine.
  event.custom({
    type: 'create:mixing',
    ingredients: [{type: 'neoforge:single', fluid: 'petrochem:kerosene', amount: 1000}],
    results: [{id: 'aeroengineering:aviation_kerosene', amount: 1000}]
  }).id('kubejs:aviation_kerosene_from_petrochem');
});
